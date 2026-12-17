# 5. Importação e resultados

## 5.1 Configuração: `local/import/ridi-xoai.properties`

> Até 11/12/2026 a importação usava `ridi-dim.properties` (`xslt = ridi-dim.xsl`), idêntico exceto pelo XSLT e pela ausência de `bitstream_base_url`. Ver [08](08-migracao-xoai.md).

```ini
[General]
xslt = ridi-xoai.xsl                ; procurado em local/import/xsl/ e depois em import/xsl/
custom_class[] = VuFind             ; funções PHP disponíveis no XSLT (mapString, stripArticles...)
custom_class[] = VuFindWorkKeys     ; chaves de obra
truncate_custom_class = true

[Parameters]                        ; viram <xsl:param> no XSLT
institution = "Ibict"
building    = "RIDI"
id_tag_name = "identifier"          ; nome do elemento injetado por injectId
change_tracking_date_tag_name = "datestamp"   ; nome do elemento injetado por injectDate
bitstream_base_url = "https://ridi.ibict.br/server/api/core/bitstreams/"   ; links de PDF e miniatura
workKey_include_regEx = ""
workKey_exclude_regEx = ""
workKey_transliterator_rules = ":: NFD; :: lower; :: Latin; :: [^[:letter:] [:number:]] Remove; :: NFKC;"
```

## 5.2 Execução

```bash
# importa todos os *.xml de local/harvest/RIDI/ e move os bem-sucedidos para processed/
docker compose exec -u www-data web harvest/batch-import-xsl.sh RIDI ridi-xoai.properties

# remove do índice os registros excluídos na origem (*.delete) e otimiza
docker compose exec -u www-data web harvest/batch-delete.sh RIDI
```

O `batch-import-xsl.sh` chama `import/import-xsl.php <arquivo> ridi-xoai.properties` para cada arquivo (um processo PHP por arquivo: 1.252 arquivos levaram 3 min 33 s). **Arquivos que falham permanecem na pasta** da fonte — basta corrigir e rodar o lote de novo, que só os pendentes serão processados.

## 5.3 Histórico da execução

| Tentativa | Resultado | Ação |
| --- | --- | --- |
| XSLT padrão `dspace-dim.xsl`, modo `--test-only` | Documento gerado, mas sem autor, idioma cru, instituição/coleção de exemplo (ver [04 §4.2](04-normalizacao.md#42-falhas-do-xslt-padrão-dspace-dimxsl-nos-dados-do-ridi)) | Criado `ridi-dim.xsl` |
| `ridi-dim.xsl` v1, lote completo | **33 importados, 65 com `Fatal error: 400 Bad Request`** | Diagnóstico abaixo |
| `ridi-dim.xsl` v2 (resumos concatenados), lote | 65 restantes importados; 0 erros | — |
| `batch-delete.sh RIDI` | 2 registros excluídos processados | — |
| **14/12/2026**: `ridi-xoai.xsl`, coleta **completa** em `xoai` | 1.252 importados, **0 erros**; 11 exclusões processadas | Paridade com o `dim` conferida ([08 §8.5](08-migracao-xoai.md#85-validação-paridade-com-o-dim)) |
| Perfil sobre a coleção completa | Idioma `fra` sem tradução (4); **ORCID como orientador/banca** (2 registros); **coorientador como "Orientador"** (120 registros) | `fra = fre` no mapa de idioma; regra de `advisor`/`advisor-co`/`referee` corrigida ([04 §4.2](04-normalizacao.md#42-falhas-do-xslt-padrão-dspace-dimxsl-nos-dados-do-ridi)); papel `ths-co` e rótulos locais |
| Reimportação completa | 1.252 importados, 0 erros; nenhum ORCID em `author2` | — |

### Diagnóstico do erro 400

O `import-xsl.php` mostra apenas `Fatal error: 400 Bad Request`. Para ver a mensagem do Solr, o documento transformado foi enviado manualmente:

```bash
docker compose exec -T -u www-data web sh -c \
  "cd import && php import-xsl.php --test-only ../local/harvest/RIDI/<arquivo>.xml ridi-xoai.properties" > doc.xml
curl -s 'http://localhost:8983/solr/biblio/update' -H 'Content-Type: text/xml' --data-binary @doc.xml
```

```
multiple values encountered for non multiValued field description
```

(A mesma mensagem aparece em `docker compose logs solr`.) Os registros afetados eram os que têm `description.resumo` **e** `description.abstract`. Solução: concatenar os resumos em um único valor ([04 §4.3](04-normalizacao.md#editora-resumo-periódico-e-identificadores)).

## 5.4 Resultado no índice

Consulta ao Solr após a coleta completa em `xoai` e a reimportação com as correções (14/12/2026):

| Métrica | Coleção completa (`xoai`) | Teste de 11/12 (`dim`, 98) |
| --- | ---: | ---: |
| Documentos no índice | **1.252** (1.263 coletados − 11 excluídos) | 98 |
| Com `author` | 1.252 (100%); com o XSLT padrão seriam 0 | 98 |
| Com `publishDate` | 1.251; intervalo **1968 – 2026** (1 registro sem data na origem) | 98; 1972 – 2026 |
| Com `collection` e `url` | 1.252 | 98 |
| Com **link para arquivo** (PDF etc.) | **1.248** (todos os `open.access`) | — |
| Com **miniatura** (`thumbnail`) | **1.225** | — |
| Com `description` | 1.146 (os demais não têm resumo na origem) | 91 |
| Com orientador (`ths`) / coorientador (`ths-co`) / banca (`dgc`) | 473 / 120 / 451 | 38 / — / 38 |
| Com `issn` / `isbn` / `title_alt` / `container_title` | 442 / 160 / 259 / 213 | 35 / — / 23 / — |
| Termos distintos na faceta de assunto | 4.221, com **297 grupos** que só diferem por caixa, acento ou ponto final ([07 §7.2](07-pendencias.md#72-limitações-conhecidas-da-normalização)) | 473 / 14 grupos |

Facetas:

| Faceta | Valores |
| --- | --- |
| `format` | Artigo 382 · Dissertação 262 · Trabalho em evento 228 · Tese 211 · Livro 103 · Capítulo de livro 33 · Apresentação 28 · Outro 1 |
| `language` | Portuguese 1.207 · English 33 · Spanish 8 · French 4 |
| `collection` | Teses e Dissertações do PPGCI IBICT-UFRJ 442 · Artigos em Revistas publicadas no Brasil 333 · Trabalhos apresentados em Congresso no Brasil 226 · Livros e Capítulos de Livros Nacionais 142 · Trabalhos apresentados em Congresso no Exterior 36 · Artigos em Revistas publicadas no Exterior 21 · Teses de Doutorado 18 · Artigos em Revistas publicadas no Brasil (IBBD) 17 · Dissertações de Mestrado 11 · Dissertações de Mestrado (IBBD) 2 · Teses e Dissertações do PPGCI IBICT-UFF 2 · Artigos em Revistas publicadas no Exterior (IBBD) 1 · Trabalhos apresentados em Congresso no Exterior (IBBD) 1 |

Sem a normalização, `format` teria "Artigo" (281) e "Artigo de Periódico" (101) separados, e `language` teria "por", "Português", "eng", "Inglês" e "fra" como valores distintos.

## 5.5 Validação na interface

| Verificação | Resultado |
| --- | --- |
| `http://localhost:8090/vufind/Search/Results?lookfor=informação` | 1.168 resultados (93 no teste de 98) |
| `http://localhost:8090/vufind/Record/ridi-123456789-1022` | HTTP 200; exibe autora, **Orientador**, **Membro da banca**, "Dissertação", miniatura como capa, link do handle e link direto do PDF |
| `http://localhost:8090/vufind/Record/ridi-123456789-1162` | Exibe **Orientador**, **Coorientador** e **Membro da banca** (rótulos de `local/languages/CreatorRoles/pt-br.ini`) |
| Registro embargado `ridi-123456789-408` | Só o link do handle, sem PDF |
| Interface | Em português (`language = pt-br`) |

## 5.6 Reimportar

Depois de alterar o XSLT ou os mapas, é preciso reprocessar os registros:

```bash
# devolver os XML processados para a pasta da fonte e reimportar
mv local/harvest/RIDI/processed/*.xml local/harvest/RIDI/
docker compose exec -u www-data web harvest/batch-import-xsl.sh RIDI ridi-xoai.properties
```

Alterações nos rótulos (`local/languages/`) não exigem reimportação; basta limpar o cache de idiomas: `rm -rf local/cache/languages/*`.

Para remover **apenas** os registros do RIDI do índice (sem afetar outras fontes):

```bash
curl 'http://localhost:8983/solr/biblio/update?commit=true' -H 'Content-Type: application/json' \
     -d '{"delete":{"query":"building:RIDI"}}'
```

## 5.7 Observação

Durante o teste do ambiente foram importados 10 registros MARC de exemplo (`tests/data/journals.mrc`, via `import-marc.sh`) para validar o caminho SolrMarc (que será usado no Koha). Eles foram removidos antes da importação do RIDI (`delete query record_format:marc`).
