
library(shiny)
library(DBI)
library(DT)
library(sodium)
library(RSQLite)

source("ui.R", local = TRUE)

# Conexão com os bancos de dados

# Banco de usuários
usr <- dbConnect(SQLite(), "usuarios.sqlite")

dbExecute(usr, "
  CREATE TABLE IF NOT EXISTS usuario (
    email     TEXT PRIMARY KEY,
    nome      TEXT NOT NULL,
    hash      TEXT NOT NULL,
    criado_em TEXT NOT NULL
  )
")

# Banco com os percentis SJR 
con <- dbConnect(SQLite(), "sjr.sqlite")

onStop(function() {
  dbDisconnect(usr)
  dbDisconnect(con)
})

# Verifica se o e-mail tem um formato válido (nome@dominio.ext)
email_ok <- function(x) {
  grepl("^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$", x)
}


# Leitura do currículo Lattes
#    Aceita o HTML salvo pelo navegador ou o XML exportado pelo Lattes.
#    Retorna o nome do pesquisador e uma tabela com: titulo, periodico, issn, ano.

ler_lattes <- function(arquivo, nome_original) {

  extensao <- tolower(tools::file_ext(nome_original))

  if (extensao == "xml") {
    ler_lattes_xml(arquivo)
  } else {
    ler_lattes_html(arquivo)
  }
}


# Currículo em HTML 
ler_lattes_html <- function(arquivo) {

  texto <- readLines(arquivo, n = 30, warn = FALSE)
  codificacao <- if (any(grepl("charset=\"?utf-8", texto, ignore.case = TRUE, useBytes = TRUE))) {
    "UTF-8"
  } else {
    "windows-1252"
  }

  pagina <- tryCatch(
    xml2::read_html(arquivo, encoding = codificacao),
    error = function(e) stop("Não foi possível ler o currículo Lattes em HTML.", call. = FALSE)
  )

  artigos <- xml2::xml_find_all(pagina, "//div[contains(@class, 'artigo-completo')]")

  if (length(artigos) == 0) {
    stop("Nenhum artigo encontrado. Envie a página do currículo Lattes salva pelo navegador.",
         call. = FALSE)
  }

  link <- xml2::xml_attr(xml2::xml_find_first(artigos, ".//span[@cvuri]"), "cvuri")
  link[is.na(link)] <- ""
  campo_do_link <- function(campo) {
    padrao <- paste0(".*[?&]", campo, "=([^&]*).*")
    valor  <- ifelse(grepl(padrao, link), sub(padrao, "\\1", link), "")
    valor  <- vapply(valor, function(v) tryCatch(utils::URLdecode(v), error = function(e) v),
                     "", USE.NAMES = FALSE)
    trimws(gsub("\\s+", " ", valor))
  }

  issn <- xml2::xml_attr(xml2::xml_find_first(artigos, ".//img[@data-issn]"), "data-issn")
  sem_issn <- is.na(issn) | issn == ""
  issn[sem_issn] <- campo_do_link("issn")[sem_issn]

  ano <- xml2::xml_text(xml2::xml_find_first(artigos, ".//span[@data-tipo-ordenacao='ano']"))

  tabela <- data.frame(
    titulo    = campo_do_link("titulo"),
    periodico = campo_do_link("nomePeriodico"),
    issn      = issn,
    ano       = suppressWarnings(as.integer(ano)),
    stringsAsFactors = FALSE
  )

  nome <- xml2::xml_text(xml2::xml_find_first(pagina, "//h2[contains(@class, 'nome')]"))

  list(nome = trimws(nome), art = tabela)
}


# Currículo em XML 
ler_lattes_xml <- function(arquivo) {

  doc <- tryCatch(
    xml2::read_xml(arquivo),
    error = function(e) stop("Arquivo XML inválido ou corrompido.", call. = FALSE)
  )

  if (xml2::xml_name(doc) != "CURRICULO-VITAE") {
    stop("O XML enviado não é um currículo Lattes.", call. = FALSE)
  }

  artigos <- xml2::xml_find_all(doc, ".//PRODUCAO-BIBLIOGRAFICA/ARTIGOS-PUBLICADOS/ARTIGO-PUBLICADO")
  basico  <- xml2::xml_find_first(artigos, "DADOS-BASICOS-DO-ARTIGO")
  detalhe <- xml2::xml_find_first(artigos, "DETALHAMENTO-DO-ARTIGO")

  tabela <- data.frame(
    titulo    = xml2::xml_attr(basico,  "TITULO-DO-ARTIGO"),
    periodico = xml2::xml_attr(detalhe, "TITULO-DO-PERIODICO-OU-REVISTA"),
    issn      = xml2::xml_attr(detalhe, "ISSN"),
    ano       = suppressWarnings(as.integer(xml2::xml_attr(basico, "ANO-DO-ARTIGO"))),
    stringsAsFactors = FALSE
  )

  natureza <- xml2::xml_attr(basico, "NATUREZA")
  tabela <- tabela[is.na(natureza) | toupper(natureza) == "COMPLETO", ]

  nome <- xml2::xml_attr(xml2::xml_find_first(doc, ".//DADOS-GERAIS"), "NOME-COMPLETO")

  list(nome = nome, art = tabela)
}


# Período de análise (Artigo Y do case)
#    48 meses padrão
#    + os dias de licença médica (descontados primeiro)
#    + 24 meses por licença parental, até 3 licenças (máximo de +72 meses)
#    + 24 meses se PcD (docente ou familiar)
#    As extensões se acumulam.
#    A avaliação termina no ano anterior à data da solicitação.

periodo_analise <- function(con, data_solicitacao, parentalidade,
                            dias_licenca_medica, docencia_pcd) {

  data <- as.Date(data_solicitacao)

  if (as.integer(parentalidade) > 3) {
    stop("São consideradas no máximo 3 licenças de parentalidade.", call. = FALSE)
  }

  ext_parental <- 24 * as.integer(parentalidade)
  ext_pcd      <- ifelse(as.integer(docencia_pcd) == 1, 24, 0)
  meses        <- 48 + ext_parental + ext_pcd

  ano <- as.integer(format(data, "%Y"))

  # Primeiro desconta os dias de licença médica, depois os meses
  base <- data - as.integer(dias_licenca_medica)
  ano_base <- as.integer(format(base, "%Y"))
  mes <- as.integer(format(base, "%m"))
  dia <- as.integer(format(base, "%d"))

  alvo    <- ano_base * 12 + mes - 1 - meses
  ano_ini <- alvo %/% 12
  mes_ini <- alvo %% 12 + 1

  # Ajusta o dia quando o mês de início é mais curto (ex.: 31 -> 28 de fevereiro)
  inicio_mes  <- as.Date(sprintf("%04d-%02d-01", ano_ini, mes_ini))
  proximo_mes <- seq(inicio_mes, by = "month", length.out = 2)[2]
  dia <- min(dia, as.integer(proximo_mes - inicio_mes))

  data_inicio <- as.Date(sprintf("%04d-%02d-%02d", ano_ini, mes_ini, dia))

  periodo <- data.frame(
    DATA_SOLICITACAO    = data,
    EXT_PARENTAL_MESES  = ext_parental,
    EXT_DC_PCD_MESES    = ext_pcd,
    EXT_MEDICA_DIAS     = as.integer(dias_licenca_medica),
    MESES_TOTAL         = meses,
    JANELA_DIAS         = as.integer(data - data_inicio),
    DATA_INICIO_ANALISE = data_inicio,
    ANO_INICIO          = as.integer(format(data_inicio, "%Y")),
    ANO_FIM             = ano - 1
  )

  dbWriteTable(con, "PERIODO_AVALIACAO", periodo, temporary = TRUE, overwrite = TRUE)

  periodo
}

# Pontuação 

pontuar_artigos <- function(con, art) {

  entrada <- data.frame(
    ID        = seq_len(nrow(art)),
    TITULO    = as.character(art$titulo),
    PERIODICO = as.character(art$periodico),
    ISSN      = as.character(art$issn),
    ANO       = suppressWarnings(as.integer(art$ano)),
    stringsAsFactors = FALSE
  )
  dbWriteTable(con, "ARTIGO_ENTRADA", entrada, temporary = TRUE, overwrite = TRUE)

  dbExecute(con, "DROP TABLE IF EXISTS temp.ARTIGO_PONTUADO")

  dbExecute(con, "
    CREATE TEMP TABLE ARTIGO_PONTUADO AS

    -- ISSN sem hífen e sem espaços
    WITH ISSN_LIMPO AS (
      SELECT *,
             UPPER(REPLACE(REPLACE(TRIM(COALESCE(ISSN, '')), '-', ''), ' ', '')) AS ISSN_L
      FROM ARTIGO_ENTRADA
    ),

    -- ISSN completado com zeros à esquerda até 8 caracteres
    ARTIGO AS (
      SELECT *,
             CASE WHEN LENGTH(ISSN_L) BETWEEN 1 AND 8
                  THEN SUBSTR('00000000', 1, 8 - LENGTH(ISSN_L)) || ISSN_L
             END AS ISSN_PADRAO
      FROM ISSN_LIMPO
    ),

    -- Maior percentil do periódico nos 4 anos anteriores à solicitação
    PI AS (
      SELECT A.ID,
             MAX(P.PERCENTIL) AS P_I
      FROM ARTIGO A
      CROSS JOIN PERIODO_AVALIACAO W
      INNER JOIN periodico_issn I
              ON I.ISSN = A.ISSN_PADRAO
      INNER JOIN percentil_periodico_ano P
              ON P.SOURCEID = I.SOURCEID
             AND P.YEAR BETWEEN W.ANO_FIM - 3 AND W.ANO_FIM
      GROUP BY A.ID
    ),

    -- Artigos publicados dentro da janela
    NO_PERIODO AS (
      SELECT A.ID, A.ANO, A.TITULO, A.PERIODICO, A.ISSN,
             COALESCE(PI.P_I, 0) AS P_I,
             CASE WHEN PI.P_I >= 0.25 THEN PI.P_I ELSE 0 END AS P_I_COMPUTADO
      FROM ARTIGO A
      CROSS JOIN PERIODO_AVALIACAO W
      LEFT JOIN PI
             ON PI.ID = A.ID
      WHERE A.ANO BETWEEN W.ANO_INICIO AND W.ANO_FIM
    ),

    -- Ordena do maior para o menor percentil
    ORDENADO AS (
      SELECT *,
             ROW_NUMBER() OVER (ORDER BY P_I_COMPUTADO DESC, ANO DESC, ID) AS ORDEM
      FROM NO_PERIODO
    )

    -- Contam os 4 melhores com percentil >= 0,25
    SELECT *,
           CASE WHEN ORDEM <= 4 AND P_I_COMPUTADO >= 0.25 THEN 1 ELSE 0 END AS CONTA
    FROM ORDENADO
  ")

  artigos <- dbGetQuery(con, "SELECT * FROM ARTIGO_PONTUADO ORDER BY ORDEM")

  total <- dbGetQuery(con, "
    SELECT T.*,
           1.25 AS REFERENCIA,

           CASE WHEN ROUND(T.PONTUACAO, 10) >= 1.25 THEN 1 ELSE 0 END AS ATINGIU,

           CASE WHEN ROUND(T.PONTUACAO, 10) >= 1.25
                THEN 'Atingiu a pontuação'
                ELSE 'Não atingiu a pontuação'
           END AS SITUACAO,

           -- Verifica se a base SJR tem os 4 anos usados no percentil
           B.BASE_ANO_INICIO,
           B.BASE_ANO_FIM,
           CASE WHEN W.ANO_FIM - 3 >= B.BASE_ANO_INICIO AND W.ANO_FIM <= B.BASE_ANO_FIM
                THEN 1 ELSE 0
           END AS JANELA_COBERTA

    FROM (SELECT COUNT(*)                                AS N_PERIODO,
                 COALESCE(SUM(CONTA), 0)                 AS N_CONTA,
                 COALESCE(SUM(P_I_COMPUTADO * CONTA), 0) AS PONTUACAO
          FROM ARTIGO_PONTUADO) T

    CROSS JOIN PERIODO_AVALIACAO W

    CROSS JOIN (SELECT MIN(YEAR) AS BASE_ANO_INICIO,
                       MAX(YEAR) AS BASE_ANO_FIM
                FROM percentil_periodico_ano) B
  ")

  list(art = artigos, total = total)
}


# Artigos informados manualmente (até 4)

artigos_manuais <- function(input) {

  campo <- function(id) {
    valor <- input[[id]]
    if (is.null(valor) || length(valor) == 0 || is.na(valor)) "" else trimws(as.character(valor))
  }

  tabela <- data.frame(
    titulo    = sapply(1:4, function(i) campo(paste0("m_tit",  i))),
    periodico = sapply(1:4, function(i) campo(paste0("m_per",  i))),
    issn      = sapply(1:4, function(i) campo(paste0("m_issn", i))),
    ano       = sapply(1:4, function(i) suppressWarnings(as.integer(campo(paste0("m_ano", i))))),
    stringsAsFactors = FALSE
  )

  # Descarta os artigos deixados em branco
  preenchido <- tabela$titulo != "" | tabela$periodico != "" | tabela$issn != "" | !is.na(tabela$ano)
  tabela <- tabela[preenchido, ]

  if (nrow(tabela) == 0) {
    stop("Informe ao menos um artigo.", call. = FALSE)
  }
  if (any(tabela$issn == "" | is.na(tabela$ano))) {
    stop("Cada artigo informado precisa de ISSN e ano de publicação.", call. = FALSE)
  }

  tabela
}


# Servidor shiny apps

server <- function(input, output, session) {

  usuario <- reactiveVal(NULL)

  output$pagina <- renderUI({
    if (is.null(usuario())) tela_acesso else tela_app(usuario())
  })

  observeEvent(input$entrar, {

    u <- dbGetQuery(usr, "SELECT * FROM usuario WHERE email = ?",
                    params = list(tolower(trimws(input$l_email))))

    senha_certa <- nrow(u) == 1 &&
      isTRUE(tryCatch(password_verify(u$hash, input$l_senha), error = function(e) FALSE))

    if (senha_certa) {
      usuario(list(email = u$email, nome = u$nome))
    } else {
      showNotification("E-mail ou senha incorretos.", type = "error")
    }
  })

  observeEvent(input$sair, usuario(NULL))

  observeEvent(input$criar, {

    nome  <- trimws(input$c_nome)
    email <- tolower(trimws(input$c_email))
    senha <- input$c_senha

    ja_existe <- nrow(dbGetQuery(usr, "SELECT 1 FROM usuario WHERE email = ?",
                                 params = list(email))) > 0

    erro <- if (nome == "")                       "Informe seu nome."
      else if (!email_ok(email))                  "Informe um e-mail válido."
      else if (nchar(senha) < 8)                  "A senha precisa ter pelo menos 8 caracteres."
      else if (senha != input$c_senha2)           "As senhas não coincidem."
      else if (ja_existe)                         "Este e-mail já está cadastrado."
      else                                        NULL

    if (!is.null(erro)) {
      showNotification(erro, type = "error")
      return()
    }

    dbExecute(usr, "INSERT INTO usuario (email, nome, hash, criado_em) VALUES (?, ?, ?, ?)",
              params = list(email, nome, password_store(senha), format(Sys.time())))

    showNotification("Conta criada com sucesso.")
    updateTabsetPanel(session, "acesso", selected = "Entrar")
  })

  res <- eventReactive(input$ir, {

    req(usuario())

    manual <- identical(input$fonte, "manual")

    if (!manual && is.null(input$arq)) {
      showNotification("Envie o currículo Lattes (HTML ou XML).", type = "error")
      return(NULL)
    }

    num0 <- function(x) if (is.null(x) || is.na(x)) 0L else as.integer(x)

    if (num0(input$parent) < 0 || num0(input$dias) < 0) {
      showNotification("Licenças e dias de licença médica não podem ser negativos.", type = "error")
      return(NULL)
    }

    withProgress(message = "Calculando pontuação...", value = 0, {
      tryCatch({

        if (manual) {
          cv <- list(nome = "Artigos informados manualmente", art = artigos_manuais(input))
        } else {
          cv <- ler_lattes(input$arq$datapath, input$arq$name)
        }
        incProgress(0.4)

        periodo <- periodo_analise(con,
                                   data_solicitacao    = input$data,
                                   parentalidade       = num0(input$parent),
                                   dias_licenca_medica = num0(input$dias),
                                   docencia_pcd        = as.integer(isTRUE(input$pcd)))

        pontos <- pontuar_artigos(con, cv$art)
        incProgress(0.6)

        list(nome    = cv$nome,
             periodo = periodo,
             art     = pontos$art,
             total   = pontos$total,
             n_lidos = nrow(cv$art))

      }, error = function(e) {
        showNotification(conditionMessage(e), type = "error", duration = 8)
        NULL
      })
    })
  })

  # Resumo dos resultados
  output$resumo <- renderUI({

    req(input$ir > 0)
    r <- res()
    req(r)

    t   <- r$total
    per <- r$periodo
    atingiu <- t$ATINGIU == 1

    tagList(
      h3(r$nome),

      p("Janela de avaliação: ", per$MESES_TOTAL, " meses",
        " (48 padrão + ", per$EXT_PARENTAL_MESES, " parentalidade + ",
        per$EXT_DC_PCD_MESES, " PcD) + ", per$EXT_MEDICA_DIAS,
        " dias de licença médica = ", per$JANELA_DIAS, " dias · início em ",
        format(per$DATA_INICIO_ANALISE, "%d/%m/%Y")),

      p("Artigos publicados de ", per$ANO_INICIO, " a ", per$ANO_FIM,
        " · percentil SJR de ", per$ANO_FIM - 3, " a ", per$ANO_FIM,
        " · artigos lidos: ", r$n_lidos, " · no período: ", t$N_PERIODO),

      fluidRow(
        numero("Pontuação obtida",   formatC(t$PONTUACAO,  format = "f", digits = 3, decimal.mark = ",")),
        numero("Referência",         formatC(t$REFERENCIA, format = "f", digits = 2, decimal.mark = ",")),
        numero("Artigos que contam", t$N_CONTA)
      ),

      div(class = if (atingiu) "ref ref-ok" else "ref ref-nok",
          icon(if (atingiu) "check-circle" else "times-circle"),
          t$SITUACAO),

      if (t$JANELA_COBERTA == 0) {
        p(class = "aviso", style = "color:#8A1F1F;",
          "Atenção: a base SJR carregada cobre ", t$BASE_ANO_INICIO, " a ", t$BASE_ANO_FIM,
          "; o percentil usa os anos ", per$ANO_FIM - 3, " a ", per$ANO_FIM,
          ", e os anos fora da base ficam sem percentil.")
      },

      p(class = "aviso",
        "Simulação acadêmica: não constitui aprovação ou reprovação oficial.")
    )
  })

  # Tabela de artigos
  output$tabela <- renderDT({

    r <- res()
    req(r)
    a <- r$art

    tabela <- data.frame(
      Ano       = a$ANO,
      Título    = a$TITULO,
      Periódico = a$PERIODICO,
      ISSN      = a$ISSN,
      Percentil = round(a$P_I, 3),
      Pontos    = round(a$P_I_COMPUTADO * a$CONTA, 3),
      Conta     = ifelse(a$CONTA == 1, "Sim", "Não"),
      check.names = FALSE
    )

    datatable(tabela,
              rownames  = FALSE,
              selection = "none",
              options   = list(pageLength = 10)) %>%
      formatStyle("Conta",
                  target          = "row",
                  backgroundColor = styleEqual("Sim", "#EDE3F7"),
                  fontWeight      = styleEqual("Sim", "bold"))
  })
}
