# 2. Análise da fonte

Endpoint: **`https://ridi.ibict.br/server/oai/request`** (padrão do DSpace 7: `/server/oai/request`). Acesso público, sem autenticação.

## 2.1 `Identify`

| Atributo | Valor | Implicação |
| --- | --- | --- |
| `repositoryName` | Ridi | — |
| `protocolVersion` | 2.0 | Compatível com o harvester do VuFind |
| `granularity` | `YYYY-MM-DDThh:mm:ssZ` | Coleta incremental com precisão de segundos (`dateGranularity = auto` detecta) |
| `deletedRecord` | `transient` | O repositório **informa exclusões, mas sem garantia de mantê-las**. Exclusões antigas podem não aparecer numa coleta incremental → recomenda-se uma recoleta completa periódica |
| `earliestDatestamp` | 2026-12-07T14:54:49Z | Data em que o índice OAI do DSpace foi (re)construído, **não** a data dos registros. Os `datestamp` dos registros variam (ex.: 2016, 2026) |

## 2.2 Formatos disponíveis (`ListMetadataFormats`)

14 formatos: `didl`, `mods`, `ore`, `mets`, `xoai`, `datacite`, `dim`, `rioxx`, `uketd_dc`, `qdc`, `oai_dc`, `rdf`, `marc`, `etdms`.

Comparação dos candidatos (primeira página de `ListRecords`, 100 registros):

| Formato | Tamanho da página | Conteúdo | XSLT pronto no VuFind |
| --- | --- | --- | --- |
| `oai_dc` | 452 KB | Dublin Core simples (15 elementos) — perde qualificadores (orientador, banca, resumo vs. abstract, programa) | `dspace.xsl` |
| `dim` | 585 KB | Todos os metadados do DSpace com esquema/elemento/qualificador | `dspace-dim.xsl` (base) |
| **`xoai`** | **1.442 KB** | **Os mesmos metadados do `dim` + arquivos (bitstreams), políticas de acesso, miniatura, status de acesso, handle, dados do repositório** | **Não (criado `ridi-xoai.xsl`)** |
| `qdc` | 376 KB | DC qualificado, mas com perdas em campos locais | Não |
| `marc` | 353 KB | Conversão do DSpace para MARC — mapeamento genérico, perde campos locais | SolrMarc |

### Decisão: `xoai` (desde 14/12/2026; antes, `dim`)

- É o formato indicado no requisito da ferramenta de coleta.
- Preserva todos os campos qualificados usados pelo RIDI, como o `dim` (padrão de teses e dissertações: `advisor1`, `referee1..5`, `*Lattes`, `subject.cnpq`, `description.resumo`, `publisher.program`).
- Acrescenta os **arquivos** de cada item com suas políticas de acesso: permite link direto para o PDF e miniatura ([08](08-migracao-xoai.md)).
- Custo: páginas 2,5× maiores e um XSLT próprio (não há base no VuFind).

**Histórico.** Na primeira integração (11/12/2026) foi usado o `dim`: havia XSLT de referência no VuFind (`import/xsl/dspace-dim.xsl`), e os links de arquivo do `xoai` apontam para **`https://ridi.prod.ibict.br/...`**, um host diferente do público. Verificou-se depois que **`ridi.prod.ibict.br` redireciona (HTTP 301) para `ridi.ibict.br`**: o host canônico é `ridi.ibict.br`, e o XSLT reescreve os links para ele. Com isso a coleta migrou para o `xoai` ([08-migracao-xoai.md](08-migracao-xoai.md)).

## 2.3 Sets (`ListSets`)

21 sets, sem paginação: 5 comunidades (`com_*`) e 16 coleções (`col_*`).

| Comunidades (`com_`) |
| --- |
| `com_123456789_152` IBBD – Instituto Brasileiro de Bibliografia e Documentação (1954-1975) |
| `com_123456789_6` IBICT – Instituto Brasileiro de Informação em Ciência e Tecnologia (1976– ) |
| `com_123456789_1467` PPGCI IBICT |
| `com_123456789_896` PPGCI IBICT-UFF |
| `com_123456789_507` PPGCI IBICT-UFRJ |

| Coleções (`col_`) |
| --- |
| `col_123456789_8` Artigos em Revistas publicadas no Brasil · `col_123456789_209` (IBBD) |
| `col_123456789_32` Artigos em Revistas publicadas no Exterior · `col_123456789_415` (IBBD) |
| `col_123456789_19` Dissertações de Mestrado · `col_123456789_153` (IBBD) |
| `col_123456789_7` Livros e Capítulos de Livros Nacionais · `col_123456789_345` (IBBD) |
| `col_123456789_1465` Relatórios de pesquisa de pós-doutorado |
| `col_123456789_34` Teses de Doutorado |
| `col_123456789_1469` / `_897` / `_508` Teses e Dissertações do PPGCI IBICT / IBICT-UFF / IBICT-UFRJ |
| `col_123456789_37` / `_38` / `_211` Trabalhos apresentados em Congresso no Brasil / no Exterior / no Exterior (IBBD) |

Optou-se por **coletar tudo** (sem `set[]`) e usar os nomes das coleções como metadado (campo `collection`).

## 2.4 Volume

- `completeListSize = 1263` (inclui registros excluídos).
- Paginação de 100 registros por página (`resumptionToken`) → 13 requisições para a coleta completa (12 s em `xoai`).
- Coleta completa (14/12/2026): **1.252 registros ativos e 11 excluídos** (`status="deleted"`). Na primeira página: 98 ativos, 2 excluídos.

## 2.5 Perfil dos metadados

Cobertura de cada campo. A análise inicial usou a amostra de 98 registros (formato `dim`); a coluna "Completo" foi medida em 14/12/2026 sobre os 1.252 registros coletados em `xoai`:

| Campo | Amostra (98) | Completo (1.252) | Observação |
| --- | ---: | ---: | --- |
| `dc.title`, `dc.creator` | 98 | 1.252 | Presentes em todos |
| `dc.rights` | 98 | 1.251 | Ver variações abaixo |
| `dc.identifier.uri` | 98 | 1.251 | Handle |
| `dc.date.issued` | 98 | 1.251 | 1 registro sem data (`ridi-123456789-21`) |
| `dc.type` | 98 | 1.248 | |
| `dc.subject` | 97 | 1.243 | Palavras-chave, frequentemente em pt e en no mesmo registro, com repetições |
| `dc.publisher` | 96 | 1.218 | |
| `dc.description.abstract` | 87 | 1.100 | |
| `dc.identifier.citation` | 67 | 835 | Referência bibliográfica pronta |
| `dc.language` | 60 | 769 | Códigos e texto livre misturados |
| `dc.publisher.country` / `.initials` | 59 | 767 | |
| `dc.subject.cnpq` | 56 | 733 | Área do conhecimento CNPq |
| `dc.description.resumo` | 56 | 728 | Resumo em português (teses/dissertações) |
| `dc.language.iso` | 38 | 483 | |
| `dc.creator.Lattes` | 38 | 449 | URL do currículo Lattes |
| `dc.contributor.advisor1` | 38 | 460 | Orientador (mais `advisor` sem número: 13; `advisor2`: 5) |
| `dc.contributor.advisor-co1` / `-co2` | 10 | 119 / 2 | **Coorientador** |
| `dc.contributor.referee1..5` | 37…5 | 447…35 | Banca. 451 registros têm banca; em 4 ela começa em `referee2` |
| `dc.publisher.program` / `.department` | 35 | 443 | Programa de pós-graduação |
| `dc.identifier.issn` | 35 | 442 | |
| `dc.title.alternative` | 23 | 259 | Título em outro idioma |
| `dc.relation.ispartof` | 15 | 213 | Periódico/evento |
| `dc.citation.volume` / `.issue` / `.spage` / `.epage` | 8–14 | 95–187 | |
| `dc.identifier.isbn` / `.doi` | 10 / 8 | 160 / 157 | |
| `dc.creator.ID`, `dc.contributor.advisor1ID`, `.refereeNID` | 0 | 23 / 2 / 9 | **ORCID** (URL `https://orcid.org/...`) |
| `dc.contributor.editor` | 0 | 1 | |

> Correção (14/12/2026): a versão anterior desta tabela listava "`dc.contributor` (sem qualificador): 10". Esses 10 valores eram, na verdade, `dc.contributor.advisor-co1` (coorientadores). O RIDI não usa `dc.contributor` sem qualificador.

Distribuição de valores relevantes:

| Campo | Valores encontrados |
| --- | --- |
| `dc.type` | Amostra: Artigo (22), Trabalho apresentado em evento (20), Dissertação (20), Tese (18), **Artigo de Periódico (8)**, Livro (5), Apresentação (3), Capítulo de livro (2). Completo: Artigo (281), Dissertação (262), Trabalho apresentado em evento (228), Tese (211), Livro (103), **Artigo de Periódico (101)**, Capítulo de livro (33), Apresentação (28), Outro (1) |
| `dc.language` | Amostra: `por` (93), **`Português` (3)**, `spa` (1), `eng` (1). Completo: `por` (1.177), **`Português` (30)**, `eng` (29), `spa` (8), **`fra` (4)**, **`Inglês` (4)** |
| `dc.rights` | Completo: Acesso Aberto (1.218), Acesso aberto (34), **"An error occurred getting the license - uri." (24)**, **"An error occurred on the license name." (8)**, Acesso Embargado (1) |
| `others/access-status` (só `xoai`) | `open.access` (1.248), `metadata.only` (4) |
| `dc.identifier.uri` | `http://ridi.ibict.br/handle/123456789/NNN` (sempre `http`) |

Essas inconsistências são a base das regras de [04-normalizacao.md](04-normalizacao.md).

## 2.6 Estrutura de um registro (cabeçalho OAI)

```xml
<header>
  <identifier>oai:ridi.ibict.br:123456789/147</identifier>
  <datestamp>2016-06-22T19:22:58Z</datestamp>
  <setSpec>com_123456789_6</setSpec>   <!-- comunidade -->
  <setSpec>col_123456789_8</setSpec>   <!-- coleção -->
</header>
```

Cada registro pertence a uma comunidade e a uma coleção. O identificador tem o formato `oai:<host>:<handle>`.
