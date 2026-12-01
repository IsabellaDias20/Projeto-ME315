
library(shiny)
library(DBI)
library(DT)
library(sodium)
library(duckdb)

source("ui.R", local = TRUE)

# Conexão com os bancos
usr <- dbConnect(RSQLite::SQLite(), "usuarios.sqlite")
dbExecute(usr, "
  CREATE TABLE IF NOT EXISTS usuario (
    email TEXT PRIMARY KEY,
    nome TEXT NOT NULL,
    hash TEXT NOT NULL,
    admin INTEGER NOT NULL DEFAULT 0,
    criado_em TEXT NOT NULL
  )
")
con <- dbConnect(duckdb(), "scimago_sql.duckdb")

onStop(function() {
  dbDisconnect(usr)
  dbDisconnect(con, shutdown = TRUE)
})

# Código do departamento
codigo_depto <- Sys.getenv("APP_CODIGO", unset = "2")

# Verificar e-mail
email_ok <- function(x) {
  grepl("^[A-Za-z0-9._%+-]+@unicamp\\.br$", x)
}

# Leitura do Lattes - Pessoa 2
ler_lattes <- function(arquivo) {
  banco <- tempfile(fileext = ".db")
  system2("python", c("lattes_scraper.py", shQuote(arquivo), "--db", shQuote(banco)))
  lat <- dbConnect(RSQLite::SQLite(), banco)
  on.exit(dbDisconnect(lat))
  list(nome = dbGetQuery(lat, "SELECT nome FROM pesquisador")$nome[1],
       art = dbGetQuery(lat, "SELECT titulo, periodico, issn, ano FROM artigo"))
}

# Período de análise - Pessoa 4
periodo_analise <- function(con, data_solicitacao, parentalidade,
                            dias_licenca_medica, docencia_pcd) {
  dbGetQuery(con,
             "WITH ENTRADA AS
    (SELECT CAST(? AS DATE) DATA_SOLICITACAO,
     CAST(? AS INTEGER) PARENTALIDADE,
     CAST(? AS INTEGER) DIAS_LICENCA_MEDICA,
     CAST(? AS INTEGER) DOCENCIA_PCD),

    EXT AS
    (SELECT E.DATA_SOLICITACAO,
     E.DIAS_LICENCA_MEDICA EXT_MEDICA_DIAS,
     48 MESES_BASE,
     CASE WHEN E.PARENTALIDADE = 1 THEN 24 ELSE 0 END EXT_PARENTAL_MESES,
     CASE WHEN E.DOCENCIA_PCD = 1 THEN 12 ELSE 0 END EXT_DC_PCD_MESES
     FROM ENTRADA E),

    TOTAL AS
    (SELECT X.*, X.MESES_BASE + X.EXT_PARENTAL_MESES +
     X.EXT_DC_PCD_MESES MESES_TOTAL FROM EXT X),

    INI AS
    (SELECT T.*,
     CAST(T.DATA_SOLICITACAO - TO_MONTHS(T.MESES_TOTAL)
     - TO_DAYS(T.EXT_MEDICA_DIAS) AS DATE) DATA_INICIO_ANALISE
     FROM TOTAL T)

    SELECT I.DATA_SOLICITACAO, I.EXT_PARENTAL_MESES,
    I.EXT_DC_PCD_MESES, I.EXT_MEDICA_DIAS, I.MESES_TOTAL,
    I.DATA_INICIO_ANALISE, YEAR(I.DATA_INICIO_ANALISE) ANO_INICIO,
    YEAR(I.DATA_SOLICITACAO) - 1 ANO_FIM
    FROM INI I",
             params = list(as.character(as.Date(data_solicitacao)),
                           as.integer(parentalidade),
                           as.integer(dias_licenca_medica),
                           as.integer(docencia_pcd)))
}

# Consulta dos percentis - Pessoa 4
pi_no_periodo <- function(con, issn, ano_inicio, ano_fim) {
  dbGetQuery(con, "
    SELECT P.SOURCEID, E.TITLE, MAX(P.PERCENTIL) P_I,
           CASE WHEN MAX(P.PERCENTIL) >= 0.25 THEN 1 ELSE 0 END CONTA,
           CASE WHEN MAX(P.PERCENTIL) >= 0.25 THEN MAX(P.PERCENTIL) ELSE 0 END P_I_COMPUTADO
    FROM PERIODICO_CATEGORIA_ANO P
    INNER JOIN PERIODICOS E ON P.SOURCEID = E.SOURCEID
    WHERE P.SOURCEID IN (
      SELECT SOURCEID FROM PERIODICO_ISSN WHERE ISSN = ?
    )
    AND P.YEAR BETWEEN ? AND ?
    AND P.PERCENTIL IS NOT NULL
    GROUP BY P.SOURCEID, E.TITLE",
             params = list(issn, as.integer(ano_inicio), as.integer(ano_fim)))
}

# Criação da interface pessoa 5


server <- function(input, output, session) {
  
  usuario <- reactiveVal(NULL)
  
  # Navegação entre login e aplicativo
  output$pagina <- renderUI({
    if (is.null(usuario())) tela_acesso else tela_app(usuario())
  })
  
  # Login
  observeEvent(input$entrar, {
    u <- dbGetQuery(usr, "SELECT * FROM usuario WHERE email = ?",
                    params = list(tolower(trimws(input$l_email))))
    
    certo <- nrow(u) == 1 &&
      isTRUE(tryCatch(password_verify(u$hash, input$l_senha),
                      error = function(e) FALSE))
    
    if (certo) {
      usuario(list(email = u$email, nome = u$nome, admin = u$admin == 1))
    } else {
      showNotification("E-mail ou senha incorretos.", type = "error")
    }
  })
  
  observeEvent(input$sair, usuario(NULL))
  
  # Cadastro
  observeEvent(input$criar, {
    nome <- trimws(input$c_nome)
    email <- tolower(trimws(input$c_email))
    senha <- input$c_senha
    
    existe <- nrow(dbGetQuery(usr, "SELECT 1 FROM usuario WHERE email = ?",
                              params = list(email))) > 0
    
    erro <- if (!nzchar(nome)) "Informe seu nome."
    else if (!email_ok(email)) "Use seu e-mail institucional (@unicamp.br)."
    else if (nchar(senha) < 8) "A senha precisa ter pelo menos 8 caracteres."
    else if (senha != input$c_senha2) "As senhas não coincidem."
    else if (!identical(input$c_codigo, codigo_depto)) "Código do departamento incorreto."
    else if (existe) "Este e-mail já está cadastrado."
    else NULL
    
    if (!is.null(erro)) {
      showNotification(erro, type = "error")
    } else {
      primeiro <- dbGetQuery(usr, "SELECT COUNT(*) AS n FROM usuario")$n == 0
      
      dbExecute(usr, "INSERT INTO usuario VALUES (?,?,?,?,?)",
                params = list(email, nome, password_store(senha),
                              as.integer(primeiro), format(Sys.time())))
      
      showNotification("Conta criada! Agora é só entrar.")
      updateTabsetPanel(session, "acesso", selected = "Entrar")
    }
  })
  
  # Cálculo da pontuação
  res <- eventReactive(input$ir, {
    req(usuario(), input$arq)
    
    withProgress(message = "Calculando pontuação...", value = 0, {
      cv <- ler_lattes(input$arq$datapath)
      per <- periodo_analise(con, input$data, input$parent, input$dias, input$pcd)
      
      art <- cv$art
      art$p_i <- 0
      art$ano <- as.numeric(art$ano)
      
      for (i in seq_len(nrow(art))) {
        issn <- toupper(gsub("[^0-9Xx]", "", as.character(art$issn[i])))
        
        if (!is.na(issn) && nzchar(issn)) {
          issn <- sprintf("%08s", issn)
          issn <- chartr(" ", "0", issn)
          
          q <- pi_no_periodo(con, issn, per$ANO_INICIO, per$ANO_FIM)
          
          if (nrow(q) > 0)
            art$p_i[i] <- max(q$P_I_COMPUTADO, na.rm = TRUE)
        }
        
        incProgress(1 / max(1, nrow(art)))
      }
      
      art <- art[!is.na(art$ano) &
                   art$ano >= per$ANO_INICIO &
                   art$ano <= per$ANO_FIM, ]
      
      art <- art[order(-art$p_i, -art$ano), ]
      art$conta <- seq_len(nrow(art)) <= 4 & art$p_i >= 0.25
      
      list(nome = cv$nome, periodo = per, art = art)
    })
  })
  
  # Resumo dos resultados
  output$resumo <- renderUI({
    req(input$ir > 0)
    r <- res()
    
    tagList(
      h3(r$nome),
      p("Período analisado: ", r$periodo$ANO_INICIO, " a ", r$periodo$ANO_FIM),
      fluidRow(
        numero("Pontuação", sprintf("%.3f", sum(r$art$p_i[r$art$conta]))),
        numero("Artigos no período", nrow(r$art)),
        numero("Artigos que contam", sum(r$art$conta))
      )
    )
  })
  
  # Tabela de artigos
  
  output$tabela <- renderDT({
    a <- res()$art
    
    d <- data.frame(
      Ano = a$ano,
      Título = a$titulo,
      Periódico = a$periodico,
      ISSN = a$issn,
      Percentil = round(a$p_i, 3),
      Conta = ifelse(a$conta, "Sim", "Não")
    )
    
    datatable(
      d,
      rownames = FALSE,
      selection = "none",
      options = list(pageLength = 10)
    ) %>%
      formatStyle(
        "Conta",
        target = "row",
        backgroundColor = styleEqual("Sim", "#EDE3F7"),
        fontWeight = styleEqual("Sim", "bold")
      )
  })
}
