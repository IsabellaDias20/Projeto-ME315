# Avaliação da produção científica - Departamento de Estatística
# Interface da aplicação (a lógica fica em server.R)
# Pacotes: shiny, DT

library(shiny)
library(DT)

# CSS
estilo <- "
  body {
  background: #F5F3F8;
  font-family: 'Arial', sans-serif;
  color: #241638;
  }
  .topo { 
  background: linear-gradient(135deg, #241638, #493366);
  color: white; 
  padding: 28px 32px;
  border-radius: 14px; 
  margin: 25px 0; 
  display: flex;
  justify-content: space-between;
  align-items: center; 
  }
  
  .topo h2 {
  margin: 0 0 6px 0;
  font-weight: bold;
  }
  
  .topo p {
  color: #C6B7FF; 
  margin: 0; 
  }

  .quem { 
  background: rgba(255,255,255,0.15);
  padding: 8px 14px; 
  border-radius: 16px; 
  }
  
  .cartao { 
  background: white;
  padding: 26px;
  border-radius: 14px; 
  margin-bottom: 20px;
  box-shadow: 0 3px 14px rgba(0,0,0,0.06); 
  }
  
  .cartao h4 {
  color: #493366; 
  font-weight: bold; 
  margin-top: 0; 
  }
  
  .acesso {
  max-width: 440px;
  margin: 50px auto; 
  text-align: center; 
  }
  
  .acesso .tab-content {
  text-align: left;
  }
  
  .form-control { 
  border-radius: 8px; }
  
  .btn-primary { 
  background: #C86BFA; 
  border-color: #C86BFA;
  color: #241638;
  font-weight: bold;
  }
  
  .btn-primary:hover {
  background-color: #FFEE5C; 
  border-color: #241638;
  color: #241638;
  }
  
  .nav-tabs > li > a {
    color: #493366; 
  }
    
  .num { 
    background: #FFFFFF; 
    border-radius: 10px; 
    padding: 15px; 
    text-align: center; 
    border-bottom: 3px solid #FDC500;
  }
    
  .num-v { 
    font-size: 28px; 
    font-weight: bold;
    color: #493366;
  }
    
  .num-t { 
  font-size: 11px; 
  color: #82798F;
  text-transform: uppercase; 
  letter-spacing: 1px;
  }
  
  .vazio {
    text-align: center;
    color: #82798F;
    padding: 60px 10px; 
    font-size: 16px; 
  }
    
  .vazio .fa {
    font-size: 40px;
    margin-bottom: 12px; 
    color: #B9A6D9;
}

  .ref {
  margin: 18px 0 8px 0;
  padding: 14px 18px;
  border-radius: 10px;
  font-size: 18px;
  font-weight: bold;
  text-align: center;
  }

  .ref-ok {
  background: #E3F4E8;
  color: #1E6B35;
  border: 2px solid #3FA864;
  }

  .ref-nok {
  background: #FBE7E7;
  color: #8A1F1F;
  border: 2px solid #D9534F;
  }

  .aviso {
  font-size: 12px;
  color: #82798F;
  text-align: center;
  }

  .artigo-manual {
  border-top: 1px solid #E8E1EF;
  padding-top: 6px;
  }

  .card {
  background-color: #FFFFFF;
  border-radius: 10px;
  padding: 20px;
  border: 1px solid #E8E1EF;
  }

"

# Componentes

# Caixa com um número em destaque (usada no resultado)
numero <- function(titulo, valor) {
  column(4,
    div(class = "num",
      div(class = "num-v", valor),
      div(class = "num-t", titulo)
    )
  )
}

# Tela de acesso: login ou criar conta
aba_entrar <- tabPanel("Entrar", br(),
  textInput("l_email", "E-mail institucional"),
  passwordInput("l_senha", "Senha"),
  p("Esqueceu a senha? Entre em contato com o responsável pelo sistema.",
    style = "font-size: 12px; color: #777;"),
  actionButton("entrar", "Entrar", class = "btn-primary")
)

aba_criar_conta <- tabPanel("Criar conta", br(),
  textInput("c_nome", "Nome completo"),
  textInput("c_email", "E-mail institucional (@dac.unicamp.br)"),
  passwordInput("c_senha", "Senha (mínimo 8 caracteres)"),
  passwordInput("c_senha2", "Confirmar senha"),
  actionButton("criar", "Criar conta", class = "btn-primary")
)

tela_acesso <- div(class = "acesso",
  div(class = "cartao",
    h3("Credenciamento Docente"),
    p("Acesso restrito ao Departamento de Estatística | UNICAMP"),
    tabsetPanel(id = "acesso", aba_entrar, aba_criar_conta)
  )
)


# Tela principal (depois do login)

# Formulário de um artigo informado manualmente (max 4 artigos)
artigo_manual <- function(i) {
  div(class = "artigo-manual",
    h5(paste("Artigo", i)),
    textInput(paste0("m_tit", i), "Título"),
    textInput(paste0("m_per", i), "Periódico"),
    fluidRow(
      column(7, textInput(paste0("m_issn", i), "ISSN", placeholder = "0000-0000")),
      column(5, numericInput(paste0("m_ano", i), "Ano", NA, min = 1900, step = 1))
    )
  )
}

# Coluna da esquerda: dados de entrada
painel_dados <- div(class = "cartao",
  h4("Dados da avaliação"),

  radioButtons("fonte", "Origem dos artigos",
               c("Currículo Lattes" = "lattes", "Informar 4 artigos" = "manual")),

  conditionalPanel("input.fonte == 'lattes'",
    fileInput("arq", "Currículo Lattes (HTML salvo ou XML)",
              accept = c(".html", ".htm", ".xml"),
              buttonLabel = "Escolher", placeholder = "nenhum arquivo")
  ),

  conditionalPanel("input.fonte == 'manual'",
    lapply(1:4, artigo_manual)
  ),

  dateInput("data", "Data da solicitação", value = Sys.Date(), format = "dd/mm/yyyy"),
  numericInput("parent", "Licenças de parentalidade (+24 meses cada)", 0, min = 0, step = 1),
  numericInput("dias", "Dias de licença médica", 0, min = 0),
  checkboxInput("pcd", "PcD - docente ou familiar (+24 meses)"),

  actionButton("ir", "Calcular pontuação", icon = icon("search"), class = "btn-primary")
)

# Coluna da direita: resultado
painel_resultado <- div(class = "cartao",
  h4("Resultado"),
  uiOutput("resumo"),
  DTOutput("tabela")
)

tela_app <- function(u) {

  tagList(
    div(class = "topo",
      div(
        h2("Credenciamento Docente PPGE"),
        p("Avaliação da produção científica · Departamento de Estatística | UNICAMP")
      ),
      div(class = "quem",
        icon("user"), u$nome, " · ",
        actionLink("sair", "sair", style = "color: #D6CBEA")
      )
    ),
    fluidRow(
      column(4, painel_dados),
      column(8, painel_resultado)
    )
  )
}

# Página

ui <- fluidPage(
  tags$head(tags$style(HTML(estilo))),
  uiOutput("pagina")
)
