# 1. Análise da fonte: catálogo Koha da Biblioteca do Ibict

Endpoint: **`https://catalogo.biblioteca.ibict.br/cgi-bin/koha/oai.pl`** (padrão do Koha: `/cgi-bin/koha/oai.pl`). Acesso público, sem autenticação. Análise feita em 14/12/2026.

## 1.1 `Identify`

| Atributo | Valor | Implicação |
| --- | --- | --- |
| `repositoryName` | Biblioteca do IBICT | Rótulo provável da fonte na interface |
| `protocolVersion` | 2.0 | Compatível com o harvester do VuFind |
| `granularity` | `YYYY-MM-DDThh:mm:ssZ` | Coleta incremental com precisão de segundos (`dateGranularity = auto`) |
| `deletedRecord` | **`persistent`** | O Koha **mantém o registro das exclusões**: a coleta incremental recebe todas e gera os `.delete`. Ao contrário do RIDI (`transient`), não exige recoleta completa periódica por esse motivo |
| `earliestDatestamp` | 2019-07-23T18:51:24Z | |
| `compression` | gzip | |
| `baseURL` | `https://catalogo.biblioteca.ibict.br/opac/oai.pl` | **Esse endereço responde HTTP 404.** O endereço que funciona é o `/cgi-bin/koha/oai.pl`. O harvester do VuFind usa a URL do `oai.ini`, não a `baseURL`, então a coleta não é afetada, mas vale avisar a equipe do Koha (ver [03](03-decisoes-e-pendencias.md)) |

## 1.2 Formatos (`ListMetadataFormats`)

| Formato | Conteúdo | Uso |
| --- | --- | --- |
| **`marcxml`** | Registro bibliográfico MARC21 completo, em XML | **Recomendado**: o VuFind importa MARC nativamente (SolrMarc) e exibe o registro completo (aba "Visão da equipe") |
| `marc21` | Idêntico ao `marcxml` (mesmo esquema e conteúdo; só o nome do formato muda) | Alternativa equivalente |
| `oai_dc` | Dublin Core simples gerado pelo Koha | Perde autoria detalhada, classificação, notas e tipo de item; o tipo vem do leader (`manuscriptmixed material`), que está errado (§1.6) |

O Koha **não oferece** um formato com exemplares (952) separado. Os exemplares só entram no `marcxml` se a opção `include_items` estiver ativa na configuração OAI do Koha, o que **não é o caso** (§1.5).

## 1.3 Sets (`ListSets`)

```xml
<error code="noSetHierarchy">There are no OAI sets defined</error>
```

Não há sets: **toda coleta traz o catálogo inteiro**. Recortes (por tipo de item, por exemplo) só podem ser feitos na importação ou na interface, como descrito para o RIDI em [../ridi/03-coleta.md §3.5.4](../ridi/03-coleta.md#354-filtros-por-conteúdo-fora-do-protocolo). Se a equipe quiser coletar só parte do acervo na origem, o Koha permite definir sets (Administração → Configuração de sets OAI).

## 1.4 Volume, paginação e identificadores

Varredura completa de `ListIdentifiers` (`metadataPrefix=marcxml`) em 14/12/2026:

| Métrica | Valor |
| --- | ---: |
| Identificadores | **18.050** |
| Ativos | **14.609** |
| Excluídos (`status="deleted"`) | 3.441 |
| Páginas (50 registros cada) | 362 |
| Tempo total (só cabeçalhos) | 6 min 22 s |

| Característica | Detalhe | Implicação |
| --- | --- | --- |
| **Sem `completeListSize`** | O `resumptionToken` não informa o total | O harvester funciona normalmente; só não há como saber o total sem percorrer tudo |
| Ordem | **Primeiro todos os excluídos, depois os ativos.** O token traz a fase: `marcxml/50////1/0/130` (`1` = excluídos) e `marcxml/200/...///0/0/45` (`0` = ativos) | As primeiras ~70 páginas de uma coleta completa só geram `.delete` |
| Identificador | `oai:biblioteca.ibict.br:<biblionumber>` (ex.: `oai:biblioteca.ibict.br:2008`) | O `biblionumber` também está em `999 $c` (conferido em 537 de 537 registros). Prefixo proposto no VuFind: `koha-2008` |
| `001` | Número herdado do PHL (`610241136203`, `7862-0`, `410`) | **Não usar como ID** (o padrão do VuFind é `id = 001`): não é o número do Koha e não serve para montar o link do OPAC |
| `datestamp` dos ativos | 13.855 em **out/2026**, 716 em dez/2026, 13 em nov/2026, 25 antes de 2026 | Alteração em massa em out/2026 (provavelmente a migração). Como no RIDI, o `datestamp` não indica data de publicação |
| Link para o OPAC | `https://catalogo.biblioteca.ibict.br/cgi-bin/koha/opac-detail.pl?biblionumber=<n>` | Responde HTTP 200; usar como link do registro na interface |

Tamanho estimado: ~5 KB por registro em `marcxml`, ou seja, **~75 MB** e cerca de 360 páginas para a coleta completa. As páginas de teste levaram de 0,2 s a 1,3 s.

## 1.5 Perfil do MARC

Amostra **aleatória** de 150 registros ativos, sorteados de toda a faixa de `biblionumber` (1 a 31.602) e obtidos com `GetRecord`. Uma primeira amostra sequencial (537 registros dos `biblionumber` mais baixos) era dominada por eventos e foi descartada como base, por estar enviesada.

| Tag | Registros (de 150) | Observação |
| --- | ---: | --- |
| Leader, `001`, `003`, `005`, `008`, `040`, `245`, `336`–`338`, `942`, `999` | 150 | Presentes em todos |
| `650` Assunto tópico | 149 | 507 ocorrências; `$9` (link de autoridade do Koha) em quase todas; `$2` vazio ou `Br` |
| `264` Publicação | 149 | **Não há `260`**: o acervo usa `264` (RDA). Datas: `1973`, `[1990?]`, `c1985`, `[19--?]`… |
| `044` País | 143 | |
| `080` CDU | 140 | Classificação **CDU** (não LC nem CDD) |
| `090` Número de chamada local | 115 | CDU + notação de autor |
| `300` Descrição física | 104 | |
| `100` Autor pessoal | 88 | |
| `773` Item contido em | 48 | **Registros analíticos** (trabalhos em anais, artigos), ligados ao documento-fonte por título (`$t`), não por número de controle |
| `111` Evento | 42 | Congressos e reuniões: o acervo tem muitos anais |
| `700` Autor secundário | 35 | |
| `490` Série | 38 | |
| `520` Resumo | 51 | |
| `856` Link eletrônico | 24 | Hosts variados: repositórios (`repositorio.ibict.br`, `eprints.rclis.org`), sites antigos (`dici.ibict.br`, `www.ibict.br/bibvirtu`). Parte pode estar fora do ar |
| `020` ISBN | 22 | |
| `610`, `651`, `730`, `110`, `710` | 22, 16, 13, 15, 9 | |
| `041` Idioma | 1 | Quase não usado: o idioma vem do `008/35-37` |
| `998` | 113 | Campo local da migração (nome do catalogador, `$b` código) |
| **`952` Exemplares** | **0** | **Não exportado pelo OAI** |

Tipo de item (`942 $c`, com os nomes da tabela do OPAC, §1.7):

| Tipo | Amostra (150) |
| --- | ---: |
| Livro (`7`) | 72 |
| Evento (`4`) | 71 |
| Catálogo (`2`) | 4 |
| Imagem (`5`), Obra de referência (`95`), Folheto (`FOL`) | 1 cada |

## 1.6 Problemas de qualidade que afetam o VuFind

Todos os registros têm `999 $b PHL2MARC21 1.1`: o catálogo foi **migrado do PHL** para o Koha. A conversão deixou marcas que o VuFind, por padrão, usaria de forma errada:

| Problema | Evidência (amostra de 150) | Efeito no VuFind se nada for feito | Tratamento proposto |
| --- | --- | --- | --- |
| **Leader/06 sem relação com o material** | `p` (material misto) em 111 e `t` (manuscrito) em 39; nenhum `a` (texto impresso). Livros aparecem como `p` ou `t` | O formato padrão do VuFind (`getFormats`, baseado no leader) classificaria o acervo como "Materiais mistos" e "Manuscrito" | **`format` a partir do `942 $c`** com mapa próprio ([02 §2.3](02-plano-de-implementacao.md#23-mapas-de-tradução)) |
| **`008` deslocado** | 28 registros (19%) com `008` fora do tamanho padrão de 40 posições; o idioma lido em `008/35-37` vira `r d`, `g d`, `a d` | Faceta de idioma com valores sem sentido | Mapear para vazio os valores inválidos, ou ignorar `008` quando o tamanho não for 40 (método próprio) |
| **Texto sem acento em parte do acervo** | 38 registros (25%) com palavras sem acento no título, editora, assunto ou evento ("Avaliacao dos titulos", "Brasilia", "Ministerio da Educacao", "Colecao"); às vezes no mesmo registro que outras palavras acentuadas | A **busca não é afetada** (o Solr do VuFind ignora acentos com `icuFolding`). A **exibição** e as **facetas** sim: "Colecao" e "Coleção" viram valores distintos na faceta de assunto | Corrigir na origem (o Koha tem edição em lote). Não há correção automática segura no VuFind |
| `003` inconsistente | `OSt` (111), `BR-BrIBI` com e sem espaço (37), `BR-BrlBl` com "L" minúsculo (2) | Nenhum (o VuFind não usa o `003`) | Só registrar para a equipe |
| `337` com erro de digitação | `$a unmidiated` (em vez de *unmediated*) | Pequeno: o VuFind usa os campos 33X como apoio no cálculo do formato | Resolvido ao usar o `942 $c` |
| Sem `245 $c` | 0 de 150 | A indicação de responsabilidade não aparece no título | Aceitar; a autoria vem de `1XX`/`7XX` |
| Analíticos sem vínculo numérico | `773 $t` sem `$w` | Não é possível navegar do artigo para o volume de anais | Aceitar; o VuFind exibe o `773` como "Publicado em" |

## 1.7 Tipos de item (`942 $c`)

A tabela de tipos é pública: está no formulário de busca avançada do OPAC (`/cgi-bin/koha/opac-search.pl?advsearch=1`, limitadores `mc-itype`). Os 28 códigos em 14/12/2026:

| Código | Nome | Código | Nome |
| --- | --- | --- | --- |
| `1` | Áudio | `15` | Peça de museu |
| `2` | Catálogo | `16` | Periódico |
| `3` | Arquivo | `17` | Planta e Projeto |
| `4` | Evento | `18` | Projetos de pesquisa |
| `5` | Imagem | `19` | Relatório |
| `6` | Jogo, Kit | `20` | Doc. Eletrônico |
| `7` | Livro | `21` | Tese |
| `8` | Manuscrito | `22` | Video |
| `9` | Mapa | `23` | Braile |
| `10` | Norma técnica | `24` | Internet |
| `11` | Obra rara | `25` | Software |
| `12` | Outro | `95` | Obra de referência |
| `13` | Partitura | `ARTIGO` | Artigo |
| `14` | Patente | `FOL` | Folheto |
| | | `MT` | Memória Técnica |

## 1.8 Comportamento do servidor

| Observação | Detalhe | Impacto |
| --- | --- | --- |
| **HTTP 403 em um `GetRecord` específico** | `GetRecord` do `biblionumber` 2008 em `marcxml` responde `403 Forbidden` (texto puro, sem XML), de forma consistente. O mesmo registro em `oai_dc`, no OPAC e **dentro de uma página de `ListRecords`** responde normalmente | Indica um filtro de segurança (WAF) reagindo a algo na requisição ou na resposta. A coleta usa `ListRecords` e não é afetada, mas um 403 numa página de `ListRecords` interromperia a coleta. **Se a coleta completa falhar com 403, este é o primeiro suspeito** |
| Velocidade | 0,2 s a 1,3 s por página de 50 registros | Coleta completa estimada em ~10 minutos |
| Varredura de 362 páginas seguidas | Sem bloqueio por volume de requisições | Não parece haver limite de taxa |
