# 6. Consultando o OAI-PMH do RIDI manualmente

O OAI-PMH é **HTTP GET** simples, público e sem autenticação. Qualquer cliente HTTP funciona: Postman, Insomnia, `curl`, navegador. No navegador, o RIDI aplica uma folha de estilo (`static/style.xsl`) e mostra uma página formatada; no Postman/curl vem o XML bruto — que é exatamente o que o harvester do VuFind recebe.

URL base: `https://ridi.ibict.br/server/oai/request`

## 6.1 No Postman

1. Nova requisição **GET** com a URL base.
2. Aba **Params**: adicionar os parâmetros da tabela abaixo (o Postman monta a query string).
3. Na resposta, escolher a visualização **XML** (Pretty).

| Objetivo | Parâmetros |
| --- | --- |
| Informações do repositório | `verb=Identify` |
| Formatos disponíveis | `verb=ListMetadataFormats` |
| Coleções e comunidades | `verb=ListSets` |
| Registros completos (100 por página) | `verb=ListRecords`, `metadataPrefix=xoai` |
| Registros de uma coleção | `verb=ListRecords`, `metadataPrefix=xoai`, `set=col_123456789_508` |
| Registros alterados desde uma data | `verb=ListRecords`, `metadataPrefix=xoai`, `from=2026-12-01T00:00:00Z` |
| Intervalo de datas | `… from=2026-01-01T00:00:00Z`, `until=2026-06-30T23:59:59Z` |
| Um registro | `verb=GetRecord`, `metadataPrefix=xoai`, `identifier=oai:ridi.ibict.br:123456789/147` |
| Só cabeçalhos (rápido, para contar/listar IDs) | `verb=ListIdentifiers`, `metadataPrefix=oai_dc` |

Troque `metadataPrefix` para comparar formatos: `xoai` (em uso), `dim` (usado até 11/12/2026), `oai_dc`, `qdc`, `marc`, `mods`, `etdms`…

## 6.2 Paginação (`resumptionToken`)

Respostas de `ListRecords`/`ListIdentifiers` trazem no final:

```xml
<resumptionToken completeListSize="1263" cursor="0">TOKEN</resumptionToken>
```

- `completeListSize`: total de registros da consulta.
- Próxima página: **somente** `verb=ListRecords&resumptionToken=TOKEN`. O token é um argumento *exclusivo*: enviá-lo junto com `metadataPrefix`, `set` ou `from` gera erro `badArgument`.
- Na última página o elemento vem vazio. Tokens expiram; se expirar, recomece a consulta.

No Postman, dá para automatizar com um *Post-response script* que extrai o token e o grava numa variável:

```javascript
const m = pm.response.text().match(/<resumptionToken[^>]*>([^<]+)<\/resumptionToken>/);
pm.collectionVariables.set("token", m ? m[1] : "");
```

e uma segunda requisição `GET {{base}}?verb=ListRecords&resumptionToken={{token}}`.

## 6.3 Com curl

```bash
BASE="https://ridi.ibict.br/server/oai/request"

curl -s "$BASE?verb=Identify"
curl -s "$BASE?verb=ListSets"
curl -s "$BASE?verb=GetRecord&metadataPrefix=xoai&identifier=oai:ridi.ibict.br:123456789/147"
curl -s "$BASE?verb=ListRecords&metadataPrefix=xoai&set=col_123456789_508" -o pagina1.xml

# contar registros e ver o token da página
grep -c '<record>' pagina1.xml
grep -o '<resumptionToken[^>]*>[^<]*' pagina1.xml
```

Para formatar o XML no terminal: `xmllint --format -` (pacote `libxml2-utils`; disponível no contêiner `web`).

## 6.4 Respostas de erro comuns

| Código OAI | Situação |
| --- | --- |
| `badVerb` | Verbo inexistente ou ausente |
| `badArgument` | Parâmetro inválido, faltando (`metadataPrefix`) ou combinado com `resumptionToken` |
| `cannotDisseminateFormat` | `metadataPrefix` não suportado |
| `idDoesNotExist` | `identifier` inexistente no `GetRecord` (lembre do formato `oai:ridi.ibict.br:<handle>`) |
| `noRecordsMatch` | Nenhum registro no filtro (`set`/`from`/`until`) |
| `badResumptionToken` | Token inválido ou expirado |

Erros OAI vêm com **HTTP 200** e o código no corpo (`<error code="...">`) — no Postman, verifique o corpo, não só o status.

## 6.5 Relação com o VuFind

O arquivo salvo em `local/harvest/RIDI/*.xml` é o conteúdo de `<metadata>` de cada `<record>` (no formato em uso, o `<metadata xmlns="http://www.lyncode.com/xoai">`), acrescido dos elementos injetados (`identifier`, `datestamp`, `setSpec`, `setName`). Para comparar o que a fonte devolve com o que foi indexado:

1. `GetRecord` no Postman (origem).
2. `import-xsl.php --test-only` sobre o arquivo coletado (transformação) — ver [04 §4.5](04-normalizacao.md#45-como-testar-uma-regra).
3. `http://localhost:8983/solr/biblio/select?q=id:ridi-123456789-147` (índice).
