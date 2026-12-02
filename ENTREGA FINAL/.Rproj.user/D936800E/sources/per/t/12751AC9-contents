# Projeto-ME315
Sistema de avaliação credenciamento docente PPGE — Departamento de Estatística UNICAMP

## Informações acadêmicas
Integrantes: 
- Noemi Leone (RA:253905)
- Isabella Dias (RA:266906)
- Rafael Padovani (RA:194533)
- Fernanda Di Vincenzo (RA:280867)
- Geovana Barros (RA:175367)
  
## Sobre o projeto

Este projeto foi desenvolvido como parte da disciplina ME315, na Universidade Estadual de Campinas (UNICAMP).

O objetivo é desenvolver uma aplicação interativa capaz de auxiliar na avaliação da produção científica de pesquisadores para credenciamento docente PPGE, utilizando informações extraídas de seus currículos Lattes e dados bibliométricos dos periódicos científicos.

## Funcionalidades

- Cadastro e autenticação de usuários;
- Envio e leitura de currículos Lattes;
- Extração automática de artigos científicos;
- Consulta aos percentis dos periódicos na base SJR (maior percentil dos 4 anos anteriores à solicitação);
- Definição do período de análise;
- Cálculo da pontuação da produção científica;
- Visualização dos resultados em tabelas e indicadores.

## Acesso à aplicação

A aplicação está disponível em:

[ Acessar aplicação ](https://01a23367-c41b-e3e3-b0cb-dd79b4bf722d.share.connect.posit.cloud/)

### Como utilizar

1. Acesse a aplicação pelo navegador.
2. Crie uma conta com nome, e-mail e senha.
3. Entre com suas credenciais.
4. Envie seu currículo Lattes (HTML salvo pelo navegador ou XML) ou informe até 4 artigos manualmente.
5. Preencha as informações necessárias para definir o período de análise.
6. Solicite o cálculo da pontuação.
7. Consulte os resultados apresentados.

## Tecnologias utilizadas

| Tecnologia | Aplicação |
|---|---|
| R | Processamento e análise dos dados |
| Shiny | Desenvolvimento da interface web |
| SQLite | Armazenamento e consulta de dados |
| xml2 (R) | Leitura do currículo Lattes (HTML e XML) |
| renv | Registro das versões dos pacotes R |
| SJR | Fonte dos dados bibliométricos |

## Estrutura do repositório

```text
Projeto-ME315/
│
├── README.md
├── server.R
├── ui.R
├── renv.lock
├── sjr.sqlite
├── usuarios.sqlite
│
└── ENTREGA FINAL/
    ├── regras_percentil.qmd
    └── project.Rproj
```

## Organização dos arquivos

| Arquivo | Descrição |
|---|---|
| `regras_percentil.qmd` | Download da base SJR, cálculo dos percentis e geração do `sjr.sqlite` na pasta principal. |
| `project.Rproj` | Projeto do RStudio usado para rodar o `regras_percentil.qmd`. |
| `ui.R` | Construção da interface da aplicação Shiny. |
| `server.R` | Leitura do Lattes (HTML ou XML), definição do período de análise e cálculo da pontuação. |
| `sjr.sqlite` | Base com os periódicos, ISSNs e percentis SJR consultados pela aplicação. |
| `usuarios.sqlite` | Cadastro dos usuários (senhas armazenadas com hash). |
| `renv.lock` | Registro dos pacotes e versões utilizados no R. |

Os arquivos referentes à obtenção e ao tratamento da base de dados estão disponíveis na pasta `ENTREGA FINAL`. Ao renderizar o `regras_percentil.qmd`, o `sjr.sqlite` é gravado na pasta principal, onde a aplicação o lê.

## Regras de pontuação

- Artigos considerados: publicados na janela de 48 meses anterior à solicitação. A janela é estendida (Artigo Y), de forma cumulativa:
  - pelos dias de licença médica;
  - em 24 meses por licença de parentalidade, até 3 licenças (até 6 anos a mais);
  - em 24 meses para docente PcD ou com cônjuge/dependente PcD.
- O case fala em "até cinco anos" para PcD e em "ampliação de 50%"; adotamos os 50% (+2 anos) e permitimos acumular com as demais extensões.
- Percentil de cada periódico: o maior percentil SJR entre os 4 anos anteriores ao ano da solicitação, mesmo quando a janela é estendida.
- Contam os 4 artigos de maior percentil, desde que o percentil seja de pelo menos 0,25. A referência é soma ≥ 1,25.

## Limitações

- **Contas de usuário não são permanentes no servidor.** O Posit Connect Cloud não guarda arquivos gravados enquanto a aplicação está rodando: quando o servidor reinicia (por inatividade ou nova publicação), o `usuarios.sqlite` volta à versão do repositório e as contas criadas no site são perdidas, sendo preciso criar a conta de novo. Rodando localmente, as contas ficam salvas normalmente. Para manter as contas no servidor seria necessário guardar os usuários em um banco externo (por exemplo, PostgreSQL).
- A base SJR vai até 2025. Solicitações a partir de 2027 usariam anos de percentil ainda ausentes da base e a aplicação mostra um aviso nesse caso.
- A análise depende das informações do currículo Lattes enviado; artigos sem ISSN ou com ISSN fora da base SJR ficam com percentil 0.
- O resultado é uma simulação e não substitui a avaliação oficial.

---

Universidade Estadual de Campinas — UNICAMP

ME315 — Banco de Dados — 2026

**Instituição:** Universidade Estadual de Campinas (UNICAMP)  
**Disciplina:** ME315  
**Projeto:** Credenciamento Docente PPGE
