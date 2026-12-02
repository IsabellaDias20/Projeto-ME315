# Projeto-ME315
Sistema de avaliação da produção científica — Departamento de Estatística UNICAMP

## Informações acadêmicas
Integrantes: Noemi Leone (RA:253905)
             Isabella Dias (RA:266906)
             Rafael Padovani (RA:194533)
             Fernanda Di Vincezo (RA:280867)
             Geovana Barros(RA:175367)
## Sobre o projeto

Este projeto foi desenvolvido como parte da disciplina ME315, na Universidade Estadual de Campinas (UNICAMP).

O objetivo é desenvolver uma aplicação interativa capaz de auxiliar na avaliação da produção científica de pesquisadores, utilizando informações extraídas de seus currículos Lattes e dados bibliométricos dos periódicos científicos.

## Funcionalidades

- Cadastro e autenticação de usuários;
- Envio e leitura de currículos Lattes;
- Extração automática de artigos científicos;
- Consulta aos percentis dos periódicos na base SJR;
- Definição do período de análise;
- Cálculo da pontuação da produção científica;
- Visualização dos resultados em tabelas e indicadores.

## Acesso à aplicação

A aplicação está disponível em:

[ Acessar aplicação ](INSERIR_LINK_AQUI)

### Como utilizar

1. Acesse a aplicação pelo navegador.
2. Realize seu cadastro com o e-mail institucional permitido.
3. Entre com suas credenciais.
4. Envie seu currículo Lattes no formato aceito.
5. Preencha as informações necessárias para definir o período de análise.
6. Solicite o cálculo da pontuação.
7. Consulte os resultados apresentados.

## Tecnologias utilizadas

| Tecnologia | Aplicação |
|---|---|
| R | Processamento e análise dos dados |
| Shiny | Desenvolvimento da interface web |
| SQLite | Armazenamento e consulta de dados |
| Python | Extração de informações do Lattes |
| Beautiful Soup | Processamento de conteúdo HTML |
| SJR | Fonte dos dados bibliométricos |

## Estrutura do repositório

```text
Projeto-ME315/
│
├── README.md
├── server.R
├── ui.R
├── lattes_scraper.py
├── requirements.txt
├── sjr_app.sqlite
├── usuarios.sqlite
│
└── documentacao/
    ├── PERCENTIL ENTREGAR SQL.qmd
    └── prj_final.qmd
```

##  Organização dos arquivos

| Arquivo | Descrição |
|---|---|
| `prj_final_simplificado.qmd` | Obtenção e filtragem da base de dados SJR. |
| `REGRAS_PERCENTIL_SQL_ME315.qmd` | Tratamento dos dados, cálculo dos percentis e aplicação das regras dos artigos X e Y. |
| `project.Rproj` | Organização do projeto no RStudio. |
| `lattes_scraper.py` | Extração das informações dos artigos publicados a partir do currículo Lattes em HTML. |
| `ui.R` | Construção da interface da aplicação Shiny. |
| `server.R` | Funcionamento da aplicação, integração dos dados e cálculo da pontuação. |
| `renv.lock` | Registro dos pacotes e versões utilizados no R. |
| `requirements.txt` | Dependências utilizadas no código Python. |

Os arquivos referentes à obtenção e ao tratamento da base de dados estão disponíveis na pasta `ENTREGA FINAL`.
## Observações

- A análise depende das informações disponíveis no currículo Lattes enviado.
- Os indicadores bibliométricos são consultados na base SJR utilizada pelo projeto.
- Os resultados devem ser interpretados conforme os critérios de avaliação definidos para o projeto.

---



Universidade Estadual de Campinas — UNICAMP

ME315 — Banco de Dados — 2026

**Instituição:** Universidade Estadual de Campinas (UNICAMP)  
**Disciplina:** ME315  
**Projeto:** Avaliação da Produção Científica
