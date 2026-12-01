# Avaliação de produção científica - Departamento de Estatística
# Precisa na mesma pasta: scimago_sql.duckdb e lattes_scraper.py
# Pacotes: shiny, DBI, duckdb, RSQLite, DT, sodium
library(shiny)
library(DBI)
library(duckdb)
library(DT)
library(sodium)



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
  
  .nav-pills > li.active > a,
  .nav-pills > li.active > a:hover { 
  background: #493366;
  }
  
  .nav-pills > li > a,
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

  .card {
  background-color: #FFFFFF;
  border-radius: 10px;
  padding: 20px;
  border: 1px solid #E8E1EF;
  }

"

numero <- function(titulo, valor) column(4, div(class = "num", div(class = "num-v", valor),
                                                div(class = "num-t", titulo)))

# Tela de entrada / cadastro
tela_acesso <- div(class = "acesso", div(class = "cartao",
                                         h3("Produção Científica"), p("Acesso restrito ao Departamento de Estatística | UNICAMP"),
                                         tabsetPanel(id = "acesso",
                                                     tabPanel("Entrar", br(),
                                                              textInput("l_email", "E-mail institucional"),
                                                              passwordInput("l_senha", "Senha"),
                                                              p("Esqueceu a senha ? Entre em contato com o responsável pelo sistema.",
                                                                style = "font-size: 12px; color:#777;"),
                                                              actionButton("entrar", "Entrar", class = "btn-primary")),
                                                     tabPanel("Criar conta", br(),
                                                              textInput("c_nome", "Nome completo"),
                                                              textInput("c_email", "E-mail institucional (@unicamp.br)"),
                                                              passwordInput("c_senha", "Senha (mínimo 8 caracteres)"),
                                                              passwordInput("c_senha2", "Confirmar senha"),
                                                              passwordInput("c_codigo", "Código do departamento"),
                                                              actionButton("criar", "Criar conta", class = "btn-primary")))))

# Tela principal (depois do login)
tela_app <- function(u) {
  avaliacao <- tabPanel("Avaliação", br(), fluidRow(
    column(4, div(class = "cartao",
                  h4("Dados da avaliação"),
                  fileInput("arq", "Currículo Lattes (HTML salvo)", accept = ".html",
                            buttonLabel = "Escolher", placeholder = "nenhum arquivo"),
                  dateInput("data", "Data da solicitação", value = Sys.Date(), format = "dd/mm/yyyy"),
                  checkboxInput("parent", "Parentalidade (+24 meses)"),
                  numericInput("dias", "Dias de licença médica", 0, min = 0),
                  checkboxInput("pcd", "PcD - docente ou familiar (+12 meses)"),
                  actionButton("ir", "Calcular pontuação", icon = icon("search"), class = "btn-primary"))),
    column(8, div(class = "cartao", h4("Resultado"), uiOutput("resumo"), DTOutput("tabela")))))
  abas <- list(avaliacao)
  if (u$admin) abas <- c(abas, list(tabPanel("Usuários", br(), div(class = "cartao",
                                                                   h4("Contas cadastradas"), DTOutput("tab_usr"), br(),
                                                                   actionButton("remover", "Remover selecionado", class = "btn-primary")))))
  tagList(
    div(class = "topo",
        div(h2("Produção Científica"), p("Avaliação da produção científica · Departamento de Estatística | UNICAMP")),
        div(class = "quem", icon("user"), u$nome, " · ", actionLink("sair", "sair", style = "color:#D6CBEA"))),
    do.call(tabsetPanel, c(list(id = "abas", type = "pills"), abas)))
}

ui <- fluidPage(
  tags$head(
    tags$style(HTML(estilo))
    ),
  uiOutput("pagina")
  )
