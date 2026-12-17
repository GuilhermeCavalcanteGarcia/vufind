# 8. Migração do formato `dim` para `xoai`

> **Status: propostas pendentes de aprovação.** A migração introduziu regras de conversão **sem consulta à equipe interna do Ibict**: link direto para os arquivos (RIDI-35, RIDI-36), miniatura (RIDI-37), uso do status de acesso (RIDI-40, RIDI-41), exclusão de blocos técnicos da busca (RIDI-47), conversão `fra` → `fre` (RIDI-21), papel "Coorientador" (RIDI-09) e rótulo "Membro da banca" (RIDI-11). Elas estão ativas apenas no índice **local** e aguardam parecer no [registro de decisões de metadados](../metadados/registro-de-decisoes.md). Como reverter cada uma: [registro §5](../metadados/registro-de-decisoes.md#5-mudanças-da-migração-xoai-que-podem-ser-revertidas).

> Executada em 14/12/2026. A coleta do RIDI passou de `metadataPrefix=dim` para `metadataPrefix=xoai`, formato indicado no requisito da ferramenta de coleta. Ao mesmo tempo foi feita a **coleta completa** (1.263 registros), antes limitada a uma página de teste.

## 8.1 Por que migrar

O `dim` foi escolhido inicialmente ([02 §2.2](02-analise-da-fonte.md#22-formatos-disponíveis-listmetadataformats)) porque havia um XSLT de base no VuFind e porque os links de arquivo do `xoai` apontavam para um host desconhecido (`ridi.prod.ibict.br`). As duas objeções caíram:

| Objeção | Situação em 14/12/2026 |
| --- | --- |
| Host `ridi.prod.ibict.br` nos links | Ele **redireciona (HTTP 301) para `ridi.ibict.br`**. O host canônico é `ridi.ibict.br`, e os links são reescritos para ele |
| Sem XSLT pronto para `xoai` | Foi criado `ridi-xoai.xsl`, com as mesmas regras do `ridi-dim.xsl` |

E o `xoai` traz o que o `dim` não tem:

| Dado (só no `xoai`) | Uso no VuFind |
| --- | --- |
| Bundle `ORIGINAL` (arquivos do item) com política de acesso | **Link direto para o PDF** (campo `url`), só quando o arquivo tem leitura anônima |
| Bundle `THUMBNAIL` (miniatura gerada pelo DSpace) | **Capa** nos resultados e na página do registro (campo `thumbnail`) |
| `others/access-status` (`open.access`, `metadata.only`…) | Conferência: coincide com a presença de arquivo público |
| Bundle `TEXT` (texto extraído do PDF pelo DSpace) | Não usado ainda; candidato a busca em texto completo ([07](07-pendencias.md)) |

## 8.2 O que mudou

| Arquivo | Antes (`dim`) | Depois (`xoai`) |
| --- | --- | --- |
| `local/harvest/oai.ini` `[RIDI]` | `metadataPrefix = dim`, `timeout = 120`, `stopAfter = 30` | `metadataPrefix = xoai`, `timeout = 180`, **sem `stopAfter`** |
| `.properties` | `local/import/ridi-dim.properties` | **`local/import/ridi-xoai.properties`** (novo parâmetro `bitstream_base_url`) |
| XSLT | `local/import/xsl/ridi-dim.xsl` | **`local/import/xsl/ridi-xoai.xsl`** |
| `ridi_language_map.properties` | — | `fra = fre`, `deu = ger` (ver §8.5) |

`ridi-dim.xsl` e `ridi-dim.properties` foram **mantidos** como alternativa (ver §8.7). O comando de importação passa a ser:

```bash
docker compose exec -u www-data web harvest/batch-import-xsl.sh RIDI ridi-xoai.properties
```

## 8.3 Estrutura do `xoai` e como o XSLT a lê

No `dim`, cada valor é um elemento com atributos:

```xml
<dim:field mdschema="dc" element="contributor" qualifier="advisor1">Souza, Rosali Fernandez de</dim:field>
```

No `xoai`, os mesmos dados ficam **aninhados**: esquema, elemento, qualificador opcional, idioma e valor.

```xml
<metadata xmlns="http://www.lyncode.com/xoai">
  <identifier>ridi-123456789-1022</identifier>      <!-- injetados pelo harvester -->
  <datestamp>2026-05-20T13:29:43Z</datestamp>
  <setSpec>col_123456789_508</setSpec><setName>Teses e Dissertações do PPGCI IBICT-UFRJ</setName>
  <element name="dc">                               <!-- esquema -->
    <element name="contributor">                    <!-- elemento -->
      <element name="advisor1">                     <!-- qualificador -->
        <element name="none">                       <!-- idioma do valor -->
          <field name="value">Souza, Rosali Fernandez de</field>
  ...
  <element name="bundles">                          <!-- arquivos -->
    <element name="bundle"><field name="name">ORIGINAL</field>
      <element name="bitstreams"><element name="bitstream">
        <field name="format">application/pdf</field>
        <field name="url">https://ridi.prod.ibict.br/bitstreams/4bde58d6-.../download</field>
        <element name="resourcePolicies"><element name="resourcePolicy">
          <field name="group">Anonymous</field><field name="action">READ</field>
  ...
  <element name="others">                           <!-- handle, identificador interno, status de acesso -->
  <element name="repository">                       <!-- dados do repositório -->
  <element name="license">                          <!-- licença de depósito em base64 -->
```

Regra para distinguir valor **com** e **sem** qualificador: o nível de idioma é sempre o que contém os `<field name="value">`.

| Campo DSpace | Caminho no `xoai` | Expressão no XSLT |
| --- | --- | --- |
| `dc.language` (sem qualificador) | `dc/language/pt_BR/value` | `$dc/x:element[@name='language']/x:element/x:field[@name='value']` |
| `dc.creator.Lattes` (com qualificador) | `dc/creator/Lattes/pt_BR/value` | `$dc/x:element[@name='creator']/x:element[@name='Lattes']/x:element/x:field[@name='value']` |

Por isso, `elemento/*/field` seleciona **só** os valores sem qualificador. `dc.creator.Lattes`, por exemplo, tem um nível a mais e não entra.

Outras particularidades:

- **Namespace:** a raiz usa o namespace padrão `http://www.lyncode.com/xoai`, declarado no XSLT com o prefixo `x:`. Os elementos injetados pelo harvester (`identifier`, `datestamp`, `setSpec`, `setName`) são inseridos como texto dentro da raiz e **herdam esse namespace**, por isso o XSLT os localiza por `local-name()`.
- **Assuntos sem repetição:** no `xoai`, os assuntos ficam agrupados por idioma, em elementos diferentes. A deduplicação usa uma `xsl:key` (agrupamento de Muench) em vez de `preceding-sibling`.
- **`allfields`:** inclui os valores de todos os esquemas descritivos e exclui `bundles`, `others`, `repository` e `license`. A licença em base64 e os checksums não devem ser pesquisáveis.

## 8.4 Links de arquivo e miniatura

| Regra | Motivo |
| --- | --- |
| Só bitstreams com `resourcePolicy` `group=Anonymous` e `action=READ` | Arquivos restritos ou embargados não geram link. O registro embargado (`ridi-123456789-408`, "Acesso Embargado") ficou só com o link do handle |
| `url` do PDF = `bitstream_base_url` + UUID + `/content` | O `xoai` traz `https://ridi.prod.ibict.br/bitstreams/<uuid>/download`. Esse endereço (mesmo em `ridi.ibict.br`) é a **página HTML** de download do DSpace; `https://ridi.ibict.br/server/api/core/bitstreams/<uuid>/content` entrega o **arquivo** (`application/pdf`) |
| Handle primeiro, arquivos depois | O 1º `url` é a página do item no RIDI |
| Todos os arquivos do bundle `ORIGINAL` | Alguns itens têm mais de um arquivo (1.285 bitstreams em 1.248 itens: 1.272 PDF, 5 HTML, 4 Word, 1 PowerPoint…) |
| `thumbnail` = 1ª imagem pública do bundle `THUMBNAIL` | O VuFind exibe `thumbnail` como capa (`DefaultRecord::getThumbnail()`), sem consultar serviços externos de capa |

Verificado: `curl -I` no `/content` responde `200 application/pdf` (PDF) e `200 image/jpeg` (miniatura).

## 8.5 Validação: paridade com o `dim`

Os 98 registros da coleta de teste em `dim` foram transformados pelo `ridi-dim.xsl` e comparados, campo a campo, com o resultado do `ridi-xoai.xsl` sobre os mesmos registros em `xoai` (desconsiderando `first_indexed`/`last_indexed`).

| Resultado | Registros |
| --- | ---: |
| Comparados | 98 |
| Diferenças além de PDF e miniatura | 98, **todas iguais**: o token `open.access` deixou de entrar em `allfields` |

O `open.access` vinha de um campo de status do DSpace incluído no `dim`; no `xoai` ele fica em `others`, que não é indexado. Não tem valor para a busca. **Todos os demais campos (título, autoria, orientador, banca, assuntos, idioma, tipo, resumo, identificadores, coleção, work keys) são idênticos.**

A coleta completa revelou um caso que a amostra não tinha: 4 registros com `dc.language = fra`. O VuFind usa os códigos ISO 639-2/**B** (`fre`) e o RIDI usa o 639-2/**T** (`fra`), então a faceta mostrava `fra` cru. Foram acrescentados `fra = fre` e `deu = ger` ao `ridi_language_map.properties`, e os 4 registros foram reimportados.

## 8.6 Resultado

| Métrica | `dim` (11/12, teste) | `xoai` (14/12, completo) |
| --- | ---: | ---: |
| Registros coletados | 100 (1 página) | **1.263** (13 páginas, 12 s) |
| Exclusões (`.delete`) | 2 | 11 |
| Documentos no índice | 98 | **1.252** |
| Erros de importação | 0 (após correção do `description`) | **0** |
| Com autor | 98 | 1.252 (100%) |
| Com link para arquivo | — | **1.248** (= os 1.248 `open.access`; os 4 `metadata.only` ficam só com o handle) |
| Com miniatura | — | 1.225 |
| Tamanho em disco da coleta | ~0,6 MB | 21 MB (o `xoai` traz a licença em base64 e os metadados dos arquivos) |
| Tempo de importação | — | 3 min 33 s (1.252 arquivos) |

Os números do índice completo e as facetas estão em [05 §5.4](05-importacao-e-resultados.md#54-resultado-no-índice).

## 8.7 Voltar para o `dim` (se necessário)

```bash
# 1. local/harvest/oai.ini: metadataPrefix = dim
# 2. recoletar tudo
rm -f local/harvest/RIDI/last_harvest.txt local/harvest/RIDI/processed/*.xml
docker compose exec -u www-data web php harvest/harvest_oai.php RIDI
# 3. importar com o XSLT antigo
docker compose exec -u www-data web harvest/batch-import-xsl.sh RIDI ridi-dim.properties
```

Os IDs são os mesmos nos dois formatos (`ridi-123456789-NNN`), portanto a reimportação sobrescreve os documentos sem duplicar.
