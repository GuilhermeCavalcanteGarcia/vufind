# Integração com Bibliotecas e Fontes Externas (OAI-PMH & Harvest)

> Documento central do projeto. Fundamentos: Capítulos 1, 3 e 6 de `doc-vufinda.pdf` (IBICT, 2019 — estudo de caso ENAP). Verificado contra o código do VuFind **11.1.0** deste repositório (`harvest/`, `import/`, `module/VuFindConsole`, `module/VuFind/src/VuFind/XSLT`).

Ver também: [architecture.md](architecture.md) · [execution.md](execution.md) · [debugging.md](debugging.md) · [development.md](development.md) · **[ridi/](ridi/README.md) — integração RIDI (1ª fonte coletada e indexada)**

---

## 1. Visão do pipeline

```
Fonte OAI-PMH ──► harvest_oai.php ──► local/harvest/<SECAO>/*.xml
                                              │
                         ┌────────────────────┴───────────────────┐
                         ▼                                        ▼
        oai_dc / DIM / NLM / ETDMS / MARCXML (1 reg./arquivo)   MARCXML combinado
        batch-import-xsl.sh  → import-xsl.php                   batch-import-marc.sh → SolrMarc
        <fonte>.properties + xsl/<fonte>.xsl                    marc.properties (+ marc_local)
                         └────────────────────┬───────────────────┘
                                              ▼
                                  Solr (core biblio) → interface VuFind
```

Passos de uma integração nova (checklist):

1. Descobrir o endpoint OAI-PMH, os `sets` e os `metadataPrefix` disponíveis (§2.3).
2. Declarar a fonte em `oai.ini` (§3).
3. Coletar com `harvest_oai.php` (§3.3).
4. Escolher/criar `.properties` + `.xsl` (ou propriedades MARC) (§4–5).
5. Testar com `--test-only` (§4.4).
6. Importar em lote (§4.5), reconstruir AlphaBrowse e otimizar.
7. Configurar facetas/busca para o campo `format`/`collection` (ver [development.md](development.md)).
8. Agendar em cron (ver [execution.md](execution.md)).

---

## 2. Protocolo OAI-PMH

_Open Archives Initiative – Protocol for Metadata Harvesting_ define interoperabilidade **independente de aplicação**, baseada em coleta de metadados via HTTP + XML.

### 2.1 Papéis

| Papel                                         | Descrição                                                             | No projeto                                   |
| --------------------------------------------- | --------------------------------------------------------------------- | -------------------------------------------- |
| **Provedor de Dados** (_data provider_)       | Sistema que expõe metadados via OAI-PMH                               | DSpace, OJS, Omeka, Koha                     |
| **Provedor de Serviços** (_service provider_) | Cliente (_harvester_) que coleta e oferece serviços de valor agregado | **VuFind** (`harvest_oai.php` + índice Solr) |

Três entidades distintas: **recurso** (o objeto descrito; fora do escopo do protocolo), **item** (constituinte do repositório de onde os metadados do recurso são disseminados; tem um identificador único em sintaxe URI) e **registro** (_record_ — o metadado em um formato específico, devolvido como XML).

### 2.2 Verbos

O livro enumera os verbos de coleta; o protocolo OAI-PMH 2.0 define seis solicitações, mais `Identify`:

| Verbo                 | Função                                                                          | Argumentos                                      |
| --------------------- | ------------------------------------------------------------------------------- | ----------------------------------------------- |
| `Identify`            | Informações do repositório (nome, granularidade de datas, política de deleções) | —                                               |
| `ListMetadataFormats` | Formatos de metadados suportados (`oai_dc`, `marcxml`, `oai_dim`...)            | `identifier` (opc.)                             |
| `ListSets`            | Estrutura de _sets_ (agrupamentos, planos ou hierárquicos) para coleta seletiva | —                                               |
| `ListIdentifiers`     | Só cabeçalhos (identificador, datestamp, setSpec, status)                       | `metadataPrefix`; `from`, `until`, `set` (opc.) |
| `ListRecords`         | Coleta de registros completos; paginação por `resumptionToken`                  | `metadataPrefix`; `from`, `until`, `set` (opc.) |
| `GetRecord`           | Um único registro                                                               | `identifier` + `metadataPrefix` (obrigatórios)  |

Detalhes relevantes:

- Registros **excluídos** aparecem com `<header status="deleted">` e sem metadados, se o repositório mantiver controle de deleções (`Identify → deletedRecord`).
- A coleta incremental usa `from`/`until` com a **granularidade** informada em `Identify` (`YYYY-MM-DD` ou `YYYY-MM-DDThh:mm:ssZ`); é o que o parâmetro `dateGranularity` do `oai.ini` controla.
- Identificadores têm a forma `oai:host:id`; devem ser tratados com `idSearch`/`idReplace` (§3.2).

### 2.3 Descobrindo a fonte (teste manual)

```bash
BASE="https://repositorio.enap.gov.br/oai/request"          # exemplo do livro
curl -s "$BASE?verb=Identify"            | xmllint --format - | head -40
curl -s "$BASE?verb=ListMetadataFormats" | xmllint --format -
curl -s "$BASE?verb=ListSets"            | xmllint --format - | head -60
curl -s "$BASE?verb=ListRecords&metadataPrefix=oai_dc" | xmllint --format - | head -80
```

Endpoints usados no estudo de caso ENAP (podem ter mudado desde 2019; valide antes de usar):

| Sistema | URL OAI-PMH                                                | Formato   |
| ------- | ---------------------------------------------------------- | --------- |
| DSpace  | `https://repositorio.enap.gov.br/oai/request`              | `oai_dc`  |
| Omeka   | `https://exposicao.enap.gov.br/oai-pmh-repository/request` | `oai_dc`  |
| OJS     | `https://revista.enap.gov.br/index.php/RSP/oai`            | `oai_dc`  |
| Koha    | `https://acervo.enap.gov.br/cgi-bin/koha/oai.pl`           | `marcxml` |

Padrões típicos de endpoint: DSpace 6 `/oai/request`; DSpace 7 `/server/oai/request`; OJS `/index.php/<revista>/oai`; Omeka (plugin OAI-PMH Repository) `/oai-pmh-repository/request`; Koha `/cgi-bin/koha/oai.pl` (precisa estar habilitado em _Preferências do sistema_).

### 2.4 Formatos de metadados (Cap. 3 do livro)

| Formato     | `metadataPrefix`  | Descrição                                                                                                                                                                                                                    |
| ----------- | ----------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **OAI-DC**  | `oai_dc`          | Dublin Core simples — 15 elementos: title, creator, subject, description, publisher, contributor, date, type, format, identifier, source, language, relation, coverage, rights                                               |
| **QDC**     | `qdc` / variantes | Dublin Core **qualificado**: _refinamentos de elemento_ (ex.: `title.alternative`, `description.abstract`, `date.issued`, `coverage.spatial`) e _esquemas de codificação_ (LCSH, MeSH, DDC, UDC, W3C-DTF, ISO 639-2, URI...) |
| **MARCXML** | `marcxml`         | MARC21 em XML: campos de controle (001, 003, 005, 006, 007, 008) e de dados (010–8XX) com indicadores e subcampos                                                                                                            |
| **DIM**     | `dim` / `oai_dim` | DSpace Intermediate Metadata — representação XML do modelo interno do DSpace (QDC extensível a qualquer esquema/elemento/qualificador)                                                                                       |
| **NLM**     | `nlm`             | Citações MEDLINE/PubMed (ANSI/NISO Z39.29) para artigos de periódicos                                                                                                                                                        |
| **ETDMS**   | `oai_etdms`       | Metadados para teses e dissertações eletrônicas (Dublin Core + elemento `thesis`)                                                                                                                                            |

O `metadataPrefix` define **qual XSLT/propriedades** usar na importação. O repositório já traz XSLT/`.properties` para: `dspace` (oai_dc), `dspace-dim`, `ojs`, `nlm_ojs`, `doaj`, `ndltd` (ETDMS), `intech`, `gsdl`, `archivesspace`, `subjectsplus`, `vudl_FOXML`, `raw`, `sitemap`; MARC é tratado por SolrMarc (`marc.properties`).

---

## 3. Configuração das fontes: `oai.ini`

Arquivo: `harvest/oai.ini` (no repositório todas as seções vêm **comentadas**). Recomendado: copie para `local/harvest/oai.ini` para não alterar o núcleo.

### 3.1 Sintaxe e parâmetros

Cada **seção** `[NOME]` vira (a) um alvo que pode ser passado ao `harvest_oai.php` e (b) o **subdiretório** `local/harvest/NOME/` onde os XML são gravados.

```ini
[NOME]
url               = http://urlAplicacao.br/oai          ; (obrigatório) URL base OAI-PMH
set[]             = meu_set                             ; vários sets: repetir set[] = x; omitir = tudo
metadataPrefix    = oai_dc                              ; padrão oai_dc
timeout           = 60                                  ; segundos por requisição
combineRecords    = false                               ; true = vários registros por arquivo (típico p/ MARC)
combineRecordsTag = <collection>                        ; tag que envolve os registros combinados
idSearch[]        = "/^oai:host.exemplo:/"              ; regex de busca no ID (pares com idReplace)
idReplace[]       = "ds-"                               ; substituição correspondente
injectId          = "identifier"                        ; injeta o ID tratado numa tag XML do metadado
injectDate        = "datestamp"                         ; injeta o datestamp numa tag XML
injectSetName     = false
injectSetSpec     = false
injectHeaderElements[] = hierarchy                      ; copia elementos do header (raro)
dateGranularity   = auto                                ; auto | YYYY-MM-DDThh:mm:ssZ | YYYY-MM-DD
harvestedIdLog    = harvest.log                         ; lista os IDs não excluídos coletados
verbose           = false                               ; true p/ depurar
autosslca         = true
sslcapath         = "/etc/ssl/certs"                    ; Debian
sslcafile         = "/etc/pki/tls/cert.pem"             ; CentOS
sslverifypeer     = true                                ; não recomendado false
sanitize          = true                                ; remove caracteres XML ilegais da resposta
sanitizeRegex[]   = "/[^\x{0009}\x{000a}\x{000d}\x{0020}-\x{D7FF}\x{E000}-\x{FFFD}]+/u"
badXMLLog         = bad.log                             ; guarda cópias do XML inválido corrigido
httpUser          = usuario                             ; Basic Auth (com httpPass)
httpPass          = senha
stopAfter         = 100                                 ; (11.x) limita registros — útil em testes
proxy_host        = "meu.proxy"                         ; proxy HTTP
proxy_port        = 8080
globalSearch[]    = "/regex/"                           ; regex aplicada ao XML bruto
globalReplace[]   = "substituição"
```

Notas por parâmetro:

- **`set`** — valores vêm de `<setSpec>` em `ListSets`. Em DSpace costuma ser `com_123456789_1` (comunidade) ou `col_...` (coleção).
- **`combineRecords`** — o padrão (`false`) cria **um arquivo por registro**, adequado aos XSLT de exemplo (que processam um registro por vez). `true` é voltado a MARC, e é usado com `batch-import-marc.sh`/`merge-marc.php`. Para OJS em lote existe o exemplo `import/xsl/ojs-multirecord.xsl` (VuFind ≥ 6.0) — verifique no seu `import/xsl/` antes de usar.
- **`idSearch`/`idReplace`** — arrays **pareados** (a 1ª busca com o 1º replace, e assim por diante). Úteis para (i) trocar `oai:host:` por um prefixo curto e único por fonte (`ds-`, `ojs-`, `os-`) — evita colisão de IDs entre sistemas no mesmo índice — e (ii) trocar `/` por `-` (IDs viram nome de arquivo).
- **`injectId`/`injectDate`** — o XSLT lê o ID em `//identifier` (nome definido pelo parâmetro `id_tag_name` do `.properties`). Sem `injectId`, o XSLT não encontra o `id` do documento Solr.
- **`sanitize`** — habilite quando o provedor devolver XML inválido (caracteres de controle), erro comum que interrompe a coleta.
- **`dateGranularity = auto`** consulta `Identify`; use valor fixo se o provedor mentir sobre a granularidade.

### 3.2 Exemplos prontos (do livro, §3.1.1 e Cap. 6)

> **Atenção — placeholder:** os exemplos do livro usam `"/^oai:myuniversity.edu:/"`. Substitua pelo prefixo **real** do `oai:` identifier da fonte (veja em `Identify` ou em um `ListIdentifiers`), caso contrário o prefixo não é removido e os IDs ficam longos/inconsistentes.

```ini
; ----- Mínimo para OJS (exemplo que acompanha o oai.ini) -----
[OJS]
url            = https://revista.enap.gov.br/index.php/RSP/oai
metadataPrefix = oai_dc
idSearch[]     = "/^oai:revista.enap.gov.br:/"
idReplace[]    = "ojs-"
idSearch[]     = "/\//"
idReplace[]    = "-"
injectId       = "identifier"
injectDate     = "datestamp"
sanitize       = true

; ----- DSpace (repositório institucional) -----
[DSPACE]
url            = https://repositorio.enap.gov.br/oai/request
metadataPrefix = oai_dc
idSearch[]     = "/^oai:repositorio.enap.gov.br:/"
idReplace[]    = "ds-"
idSearch[]     = "/\//"
idReplace[]    = "-"
injectId       = "identifier"
injectDate     = "datestamp"
sanitize       = true

; ----- Omeka (exposições) -----
[OMEKA]
url            = https://exposicao.enap.gov.br/oai-pmh-repository/request
metadataPrefix = oai_dc
idSearch[]     = "/^oai:exposicao.enap.gov.br:/"
idReplace[]    = "os-"
idSearch[]     = "/\//"
idReplace[]    = "-"
injectId       = "identifier"
injectDate     = "datestamp"
sanitize       = true

; ----- Koha (MARCXML) -----
[KOHA]
url            = https://acervo.enap.gov.br/cgi-bin/koha/oai.pl
metadataPrefix = marcxml
idSearch[]     = "/^oai:acervo.enap.gov.br:/"
idReplace[]    = "koha-"
idSearch[]     = "/\//"
idReplace[]    = "-"
injectId       = "identifier"
injectDate     = "datestamp"
sanitize       = true
```

> O exemplo do livro para o Koha omitia o `idReplace[]` do 1º par (o que desalinha os arrays). Mantenha sempre pares completos, como acima.

### 3.3 Executando a coleta

```bash
cd $VUFIND_HOME/harvest

php harvest_oai.php OJS          # uma fonte → local/harvest/OJS/
php harvest_oai.php              # TODAS as seções do oai.ini
php harvest_oai.php --help       # opções do comando (11.x)
```

Comportamento:

- **Incremental:** na primeira vez coleta tudo; nas seguintes, usa a data da última coleta (estado gravado no diretório da fonte). Para forçar recoleta completa, apague o arquivo de estado da seção (`local/harvest/<SECAO>/last_harvest.txt`/similar) — consulte `--help` e o conteúdo do diretório.
- **Saída:** `local/harvest/<SECAO>/<id>.xml` — um por registro (ou lotes se `combineRecords = true`).
- **Deleções:** o harvester cria arquivos `*.delete` para registros marcados como excluídos; processe com `harvest/batch-delete.sh <SECAO>` (aceita `-s` para pular otimização e `--id-prefix=<prefixo>`).
- Implementado pela biblioteca `VuFindHarvest` (`HarvestOaiCommand` em `module/VuFindConsole/.../Command/Harvest/`).

---

## 4. Normalização e mapeamento: XSLT e `.properties`

### 4.1 Como funciona `import-xsl.php`

`harvest/batch-import-xsl.sh` percorre `local/harvest/<SECAO>/*.xml` e chama, para cada arquivo:

```bash
cd $VUFIND_HOME/import
php import-xsl.php <arquivo.xml> <config.properties>
```

O script:

1. Lê `<config.properties>` (procura em `local/import/` e depois em `import/`);
2. Aplica a folha `xslt =` (de `import/xsl/` ou `local/import/xsl/`) sobre o XML;
3. O resultado deve ser uma **mensagem de atualização Solr** (`<add><doc><field name="...">...</field></doc></add>`);
4. Envia ao Solr; em caso de sucesso imprime `Successfully imported <arquivo>...` e o `.sh` move o XML para `local/harvest/<SECAO>/processed/`.

Opções de `import-xsl.php`: `--test-only` (exibe o XML transformado **sem** atualizar o Solr) e `--index=<backend>` (padrão `Solr`; ex.: `SolrAuth`).

### 4.2 Estrutura do arquivo `.properties`

Exemplo real: `import/dspace.properties`.

```ini
[General]
; OBRIGATÓRIO: XSLT a aplicar (relativo a import/xsl/)
xslt = dspace.xsl

; Funções PHP nativas registradas para uso no XSLT (repetível)
;php_function[] = str_replace

; Classes PHP com métodos estáticos públicos para uso no XSLT (repetível)
custom_class[] = VuFind
custom_class[] = VuFindGeo
custom_class[] = VuFindWorkKeys
; false é o recomendado (usar nome totalmente qualificado no XSLT);
; true mantém a sintaxe curta php:function('VuFind::mapString', ...)
truncate_custom_class = true

[Parameters]
; Pares chave/valor passados como <xsl:param> ao XSLT
institution = "Minha Instituição"
collection  = "Repositório Institucional"
id_tag_name = "identifier"        ; nome da tag onde injectId gravou o ID
```

Sobre o livro: ele grafa `xlst=`/`.xls` em alguns pontos — a chave correta é **`xslt`** e a extensão é **`.xsl`**.

### 4.3 Anatomia de uma folha XSLT (baseada em `import/xsl/dspace.xsl` e no exemplo do livro)

```xml
<xsl:stylesheet version="1.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:oai_dc="http://www.openarchives.org/OAI/2.0/oai_dc/"
    xmlns:dc="http://purl.org/dc/elements/1.1/"
    xmlns:php="http://php.net/xsl"
    xmlns:xlink="http://www.w3.org/2001/XMLSchema-instance">
  <xsl:output method="xml" indent="yes" encoding="utf-8"/>

  <!-- Parâmetros vindos de [Parameters] do .properties -->
  <xsl:param name="institution">Instituição</xsl:param>
  <xsl:param name="collection">Coleção</xsl:param>
  <xsl:param name="urlPrefix">http</xsl:param>

  <xsl:template match="oai_dc:dc">
    <add>
      <doc>
        <field name="id"><xsl:value-of select="//identifier"/></field>      <!-- injetado pelo harvester -->
        <field name="record_format">dspace</field>                          <!-- escolhe o record driver -->
        <field name="institution"><xsl:value-of select="$institution"/></field>
        <field name="collection"><xsl:value-of select="$collection"/></field>

        <xsl:for-each select="//dc:language[string-length() > 0]">
          <field name="language">
            <xsl:value-of select="php:function('VuFind::mapString', normalize-space(string(.)), 'language_map_iso639-1.properties')"/>
          </field>
        </xsl:for-each>

        <xsl:for-each select="//dc:subject[normalize-space()]">
          <field name="topic"><xsl:value-of select="normalize-space()"/></field>
        </xsl:for-each>

        <xsl:for-each select="//dc:creator[normalize-space()]">
          <field name="author"><xsl:value-of select="normalize-space()"/></field>
          <xsl:if test="position()=1"><field name="author_sort"><xsl:value-of select="normalize-space()"/></field></xsl:if>
        </xsl:for-each>

        <field name="title"><xsl:value-of select="//dc:title[normalize-space()][1]"/></field>
        <field name="title_short"><xsl:value-of select="//dc:title[normalize-space()][1]"/></field>
        <field name="title_full"><xsl:value-of select="//dc:title[normalize-space()][1]"/></field>
        <field name="title_sort"><xsl:value-of select="php:function('VuFind::stripArticles', string(//dc:title[normalize-space()][1]))"/></field>

        <!-- Só o ano: "30/12/2018" -> "2018" (normalização adotada na ENAP) -->
        <field name="publishDate"><xsl:value-of select="substring(//dc:date, 1, 4)"/></field>
        <field name="publishDateSort"><xsl:value-of select="substring(//dc:date, 1, 4)"/></field>

        <xsl:for-each select="//dc:identifier[starts-with(., $urlPrefix)]">
          <field name="url"><xsl:value-of select="."/></field>
        </xsl:for-each>
      </doc>
    </add>
  </xsl:template>
</xsl:stylesheet>
```

Pontos importantes:

- É **XSLT 1.0** (libxslt/PHP). Funções 2.0 (`tokenize`, `format-date`) não existem — use funções PHP via `php:function`.
- Os campos `<field name="X">` precisam existir no `solr/vufind/biblio/conf/schema.xml`. Os do Quadro 3.4 do livro já existem (§4.4).
- **`record_format`:** o livro usa `recordtype` (VuFind antigo). No código atual o campo é **`record_format`** (define o record driver; para dspace/ojs vale o mesmo valor do nome do XSLT).
- `fullrecord` (XML original, via `php:function('VuFind::xmlAsText', /)`) e `allfields` (texto concatenado para busca geral) são preenchidos pelas folhas oficiais — copie esse padrão.
- Funções utilitárias disponíveis em `VuFind::` (classe `module/VuFind/src/VuFind/XSLT/Import/VuFind.php`): `mapString`, `stripArticles`, `stripAccents`, `stripPunctuation`, `removeOuterBrackets`, `titleSortLower`, `extractEarliestYear`, `extractBestDateOrRange`, `invertName(s)`, `explode`, `implode`, `xmlAsText`, `removeTagAndReturnXMLasText`, `solrMarcStyleCleanData`.
- Mapas de tradução (`language_map_iso639-1.properties`, etc.) vivem em `import/translation_maps/` ou `local/import/translation_maps/`.
- Comentários XSLT: `<!-- ... -->`.

### 4.4 Mapeamento dos campos padrão do Solr (Quadro 3.4 do livro)

Campos de uso mais comum em integrações:

| Campo Solr                                                                                              | Tipo              | Conteúdo / uso                                                       |
| ------------------------------------------------------------------------------------------------------- | ----------------- | -------------------------------------------------------------------- |
| `id`                                                                                                    | string            | Identificador único do registro (obrigatório)                        |
| `record_format`                                                                                         | string            | Qual _record driver_ renderiza o registro                            |
| `fullrecord`                                                                                            | string            | Registro bruto (XML/MARC) para exibição; não pesquisável             |
| `allfields`                                                                                             | text              | Todo o texto pesquisável (busca "Todos os campos")                   |
| `title`, `title_short`, `title_full`, `title_sub`, `title_sort`, `title_alt`                            | text/string       | Título completo, curto, subtítulo, versão de ordenação, alternativos |
| `author`, `author2`, `author_corporate`, `author_sort`, `author_facet`, `author_role`                   | textProper/string | Autor principal, secundários, corporativo, ordenação, faceta, papéis |
| `topic`, `topic_facet`, `genre`, `geographic`, `era`                                                    | text/textFacet    | Assuntos (pesquisa) e facetas                                        |
| `publishDate`, `publishDateSort`, `publishDateRange`                                                    | string            | Ano(s) de publicação; valor único p/ ordenação; faceta de intervalo  |
| `publisher`                                                                                             | textProper        | Editora                                                              |
| `format`                                                                                                | string            | Tipo do material (livro, artigo, tese...) — faceta "Formato"         |
| `language`                                                                                              | string            | Idioma                                                               |
| `description`                                                                                           | text              | Resumo/abstract exibido                                              |
| `url`                                                                                                   | string            | URL do texto completo/recurso                                        |
| `isbn`, `issn`                                                                                          | isn               | Identificadores padronizados                                         |
| `institution`, `building`, `collection`                                                                 | string            | Facetas de instituição, biblioteca/prédio, coleção                   |
| `thumbnail`                                                                                             | string            | URL da miniatura                                                     |
| `series`, `series2`, `physical`, `edition`, `contents`                                                  | text/string       | Série, descrição física, edição, sumário                             |
| `container_title`, `container_volume`, `container_issue`, `container_start_page`, `container_reference` | text              | Para artigos: periódico-pai, volume, fascículo, página               |
| `callnumber-*`, `dewey-*`                                                                               | string            | Números de chamada (LC e Dewey) para facetas/navegação               |
| `hierarchy_*`, `is_hierarchy_id/title`                                                                  | string            | Hierarquias/coleções (ver [development.md](development.md))          |
| `long_lat`, `long_lat_display`, `long_lat_label`                                                        | geo/text          | Geolocalização                                                       |
| `fulltext`                                                                                              | text              | Texto completo extraído (Tika)                                       |

A lista autoritativa é o `schema.xml` da instalação: `grep '<field name=' solr/vufind/biblio/conf/schema.xml`.

### 4.5 Testar e importar

```bash
cd $VUFIND_HOME/import

# 1) TESTE (não grava no Solr): mostra o XML Solr resultante no terminal
php import-xsl.php --test-only ../local/harvest/OJS/ojs-123.xml ojs.properties

# 2) Importação em lote — por subdiretório de harvest/
cd ../harvest
sh batch-import-xsl.sh OJS ojs.properties           # busca em local/harvest/OJS (ou harvest/OJS)
sh batch-import-xsl.sh ../local/harvest/OJS ../import/ojs.properties   # forma usada no livro
sh batch-import-xsl.sh -s OJS ojs.properties        # -s = pula o optimize ao final
```

`batch-import-xsl.sh` resolve a pasta primeiro em `$VUFIND_LOCAL_DIR/harvest/<arg>` e depois em `$VUFIND_HOME/harvest/<arg>`; cria `processed/`; move cada XML importado com sucesso para lá e, ao final, otimiza o índice.

---

## 5. Estudos de caso (ENAP — Cap. 6 do livro)

### 5.0 Contexto e arquitetura

O IBICT, em parceria com a ENAP, integrou **DSpace, OJS, Omeka, Koha, ProQuest e Ebook Central** em um único portal ("Central de Conteúdo"). Critérios de escolha do VuFind: código aberto, solução consolidada, documentação atual, evolução contínua.

- Formato: `oai_dc` para DSpace, OJS e Omeka; `MARCXML` para Koha (e ProQuest/Ebook Central).
- **Conjunto fechado de metadados normalizados** (igual para todas as fontes): Título, Autor, Assunto, Data, Idioma, Tipo de Material, Resumo, Identificador.
- Importação e coleta diárias via cron (00:00 coleta, 01:00 importação), com o mesmo usuário que implantou o VuFind.
- Resultado: coleções no VuFind — _Biblioteca Graciliano Ramos_ (Koha), _Ebook Central_ (Koha), _Exposições ENAP_ (Omeka), _Revista do Serviço Público_ (OJS), _Repositório Institucional da ENAP_ (DSpace).

Mapeamento unificado ao Solr:

| Elemento normalizado | DC (oai_dc)                    | MARC21 (Koha)    | Campo Solr                                         |
| -------------------- | ------------------------------ | ---------------- | -------------------------------------------------- |
| Título               | `dc:title`                     | 245 $a           | `title`, `title_short`, `title_full`, `title_sort` |
| Autor                | `dc:creator`                   | 100, 110, 700 $a | `author`, `author_sort`                            |
| Assunto              | `dc:subject`                   | 600 $a           | `topic`                                            |
| Data                 | `dc:date` (só o ano)           | 260 $c           | `publishDate`, `publishDateSort`                   |
| Idioma               | `dc:language`                  | 041 $a           | `language`                                         |
| Tipo de material     | `dc:type`                      | 942 $c           | `format`                                           |
| Resumo               | `dc:abstract`/`dc:description` | 520 $a           | `description`                                      |
| Identificador/URL    | `dc:identifier`                | 999 $c           | `url`                                              |

### 5.1 Repositórios institucionais — DSpace

**Sobre:** repositório digital aberto (DuraSpace), preserva texto, imagens, vídeo, PDF etc.

**Metadados:** título, autor e assunto guardados como coletados; **data normalizada para só o ano** (`30/12/2018` → `2018`). Tipos (`dc:type`) existentes na ENAP: Acordo Internacional, Apostila, Apresentação/Slides, Artigo, Ato Normativo, Áudio/Podcast, Autoavaliação, Avaliação, Boletim, Bibliografia, Caderno, Capítulo de Livro, Catálogo, Curso Completo, Dissertação, Edital, Ensaio, Entrevista, Estudo de Caso, Exercício/Questionário, Folders/Cartilhas, Foto/Imagem/Desenho, Infográfico/Gráfico/Tabela, Livro, Manual/Modelo, Mapa/Mapa Conceitual, Matéria Jornalística, Material Multimídia, Material Textual, Módulo Completo, Monografia/TCC, Palestra, Periódico/Revista, Pesquisa, Plano de Ação, Programa, Projeto, Relato de Experiência, Relatório, Resenha, Tese, Texto para Discussão, Vídeo/Animação, Vídeo Aula. Todos vão para `format`.

**Passo a passo:**

```bash
# 1) seção [DSPACE] em oai.ini (ver §3.2)
# 2) coleta
cd $VUFIND_HOME/harvest && php harvest_oai.php DSPACE
# 3) properties: import/dspace.properties  →  xslt = dspace.xsl (já existe)
#    ajuste [Parameters]: institution, collection
# 4) teste e importação
cd ../import && php import-xsl.php --test-only ../local/harvest/DSPACE/<arq>.xml dspace.properties
cd ../harvest && sh batch-import-xsl.sh DSPACE dspace.properties
```

Para DSpace que expõe **DIM** (`metadataPrefix = dim`), use `dspace-dim.properties` / `dspace-dim.xsl`, que preservam qualificadores internos do DSpace.

### 5.2 Portais de periódicos — OJS (Open Journal Systems)

**Sobre:** plataforma do Public Knowledge Project (PKP) para gestão e publicação de periódicos científicos.

**Metadados:** `oai_dc`; o campo "tipo" é fixo como _artigo_, então **não há mapeamento** de `dc:type` (o XSLT grava `format` constante).

```bash
php harvest_oai.php OJS
sh batch-import-xsl.sh OJS ojs.properties        # ojs.properties → xslt = ojs.xsl
```

Particularidades:

- Um OJS expõe **um endpoint por revista** (`/index.php/<sigla>/oai`); crie uma seção por revista (`[OJS_RSP]`, `[OJS_ABC]`...) ou use _sets_.
- Para artigos, preencha `container_title` (revista) para ativar o _link simples_ artigo↔periódico (ver hierarquias em [development.md](development.md)).
- Há também `nlm_ojs.xsl` (formato NLM) e `ojs-multirecord.xsl` (lote com `combineRecords`) — confira em `import/xsl/`.

### 5.3 Plataformas de exposições/museus — Omeka

**Sobre:** plataforma de publicação de coleções digitais e exposições narrativas (museus, bibliotecas, arquivos); metadados Dublin Core; exige o plugin **OAI-PMH Repository**.

**Metadados:** `oai_dc`; mesma normalização de data (só o ano). Tipos (`dc:type`) na ENAP: Artigo, Artigo de revista, Artigo de jornal, Apresentação, Caso de ensino, CD-ROM, Capítulo de livro, Caderno de discussão, Cartilha, Curso, Dissertação de Mestrado, Documento, Entrevista, Especialização, Evento, Folheto, Glossário, Hyperlink, Imagem, Iniciativa, Jornal, Livro, Notícia, Nota técnica, Podcast, Programa, Portfólio, Relatório, Trabalho de conclusão de curso, Tese de Doutorado.

O repositório **não traz** `omeka.xsl`/`omeka.properties`; crie-os a partir do DSpace (`oai_dc`):

```bash
cp import/dspace.properties local/import/omeka.properties
cp import/xsl/dspace.xsl     local/import/xsl/omeka.xsl
# editar local/import/omeka.properties:
#   [General]    xslt = omeka.xsl
#   [Parameters] institution = "ENAP" ; collection = "Exposições ENAP"
# em omeka.xsl, trocar <field name="record_format">dspace</field> por "omeka"
#   (e criar o driver/template correspondente, ou manter "dspace"/SolrDefault)
php harvest_oai.php OMEKA
cd harvest && sh batch-import-xsl.sh OMEKA omeka.properties
```

Em Omeka o `dc:identifier` costuma trazer a URL do **item** (página da exposição) e, às vezes, também URLs de arquivos anexos; ajuste o filtro `starts-with(., $urlPrefix)` conforme o conteúdo real. Colocar `dc:coverage` com coordenadas habilita os campos `long_lat*` (classe `VuFindGeo`).

### 5.4 Sistemas de gestão de bibliotecas — Koha (MARCXML)

> **Koha da Biblioteca do Ibict:** análise do endpoint e plano de implementação em [koha/](koha/README.md).

**Sobre:** SIGB de código aberto (2000): catalogação, circulação, aquisições, periódicos, autoridades, OPAC. Suporta MARC21, UNIMARC, Z39.50, SRU, SIP2, ISO2709.

**Por que MARCXML e não oai_dc:** o Koha não exporta todos os registros em `oai_dc`; MARCXML preserva a catalogação completa.

#### Mapeamento MARC21 → Solr (Quadro 6.4 do livro; tags 041, 100, 110, 245, 260, 520, 600, 650, 700, 942, 999)

| Tag MARC21    | Subcampo | Campo Solr                                         |
| ------------- | -------- | -------------------------------------------------- |
| 041           | a        | `language`                                         |
| 100, 110, 700 | a        | `author`, `author_sort`                            |
| 245           | a        | `title`, `title_short`, `title_full`, `title_sort` |
| 260           | c        | `publishDate`, `publishDateSort`                   |
| 520           | a        | `description`                                      |
| 600 (e 650)   | a        | `topic`                                            |
| 942           | c        | `format` (tipo de item do Koha)                    |
| 999           | c        | `url` (biblionumber; compor com a URL do OPAC)     |

Tabela de tipos de item (942 $c) do Koha ENAP (Quadro 6.5), a ser traduzida para `format`:

| Código | Tradução         |
| ------ | ---------------- |
| L      | Livro            |
| C      | Livro Consulta   |
| R      | Livro Referência |
| E      | Livro Especial   |
| G      | Livro Geral      |
| VG     | Vídeo            |
| S      | Periódico        |
| T      | Tese             |

**Abordagem A — XSLT (a do livro, §6.11):** `koha.properties` + `koha.xsl` (não existem no repositório; precisam ser criados). Esqueleto:

```ini
; local/import/koha.properties
[General]
xslt = koha.xsl
custom_class[] = VuFind
truncate_custom_class = true
[Parameters]
institution = "ENAP"
collection  = "Biblioteca Graciliano Ramos"
id_tag_name = "identifier"
opacUrl     = "https://acervo.enap.gov.br/cgi-bin/koha/opac-detail.pl?biblionumber="
```

```xml
<!-- local/import/xsl/koha.xsl (esqueleto, XSLT 1.0) -->
<xsl:stylesheet version="1.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:marc="http://www.loc.gov/MARC21/slim"
    xmlns:php="http://php.net/xsl" exclude-result-prefixes="marc php">
  <xsl:output method="xml" indent="yes" encoding="utf-8"/>
  <xsl:param name="institution">ENAP</xsl:param>
  <xsl:param name="collection">Koha</xsl:param>
  <xsl:param name="opacUrl"/>

  <xsl:template match="/">
    <add><xsl:apply-templates select="//marc:record"/></add>
  </xsl:template>

  <xsl:template match="marc:record">
    <doc>
      <field name="id"><xsl:value-of select="//identifier"/></field>
      <field name="record_format">koha</field>
      <field name="institution"><xsl:value-of select="$institution"/></field>
      <field name="collection"><xsl:value-of select="$collection"/></field>

      <xsl:for-each select="marc:datafield[@tag='041']/marc:subfield[@code='a']">
        <field name="language"><xsl:value-of select="."/></field>
      </xsl:for-each>

      <xsl:for-each select="marc:datafield[@tag='100' or @tag='110' or @tag='700']/marc:subfield[@code='a']">
        <field name="author"><xsl:value-of select="normalize-space(.)"/></field>
        <xsl:if test="position()=1"><field name="author_sort"><xsl:value-of select="normalize-space(.)"/></field></xsl:if>
      </xsl:for-each>

      <xsl:variable name="t" select="normalize-space(marc:datafield[@tag='245']/marc:subfield[@code='a'])"/>
      <field name="title"><xsl:value-of select="$t"/></field>
      <field name="title_short"><xsl:value-of select="$t"/></field>
      <field name="title_full"><xsl:value-of select="$t"/></field>
      <field name="title_sort"><xsl:value-of select="php:function('VuFind::stripArticles', string($t))"/></field>

      <xsl:variable name="y" select="substring(normalize-space(marc:datafield[@tag='260']/marc:subfield[@code='c']), 1, 4)"/>
      <xsl:if test="$y"><field name="publishDate"><xsl:value-of select="$y"/></field>
                        <field name="publishDateSort"><xsl:value-of select="$y"/></field></xsl:if>

      <xsl:for-each select="marc:datafield[@tag='520']/marc:subfield[@code='a']">
        <field name="description"><xsl:value-of select="."/></field>
      </xsl:for-each>
      <xsl:for-each select="marc:datafield[@tag='600' or @tag='650']/marc:subfield[@code='a']">
        <field name="topic"><xsl:value-of select="."/></field>
      </xsl:for-each>

      <!-- Tipo de item (942 $c) -> format -->
      <xsl:for-each select="marc:datafield[@tag='942']/marc:subfield[@code='c']">
        <field name="format">
          <xsl:choose>
            <xsl:when test=".='L'">Livro</xsl:when>
            <xsl:when test=".='C'">Livro Consulta</xsl:when>
            <xsl:when test=".='R'">Livro Referência</xsl:when>
            <xsl:when test=".='E'">Livro Especial</xsl:when>
            <xsl:when test=".='G'">Livro Geral</xsl:when>
            <xsl:when test=".='VG'">Vídeo</xsl:when>
            <xsl:when test=".='S'">Periódico</xsl:when>
            <xsl:when test=".='T'">Tese</xsl:when>
            <xsl:otherwise><xsl:value-of select="."/></xsl:otherwise>
          </xsl:choose>
        </field>
      </xsl:for-each>

      <!-- 999 $c = biblionumber no Koha -->
      <xsl:for-each select="marc:datafield[@tag='999']/marc:subfield[@code='c']">
        <field name="url"><xsl:value-of select="concat($opacUrl, .)"/></field>
      </xsl:for-each>
    </doc>
  </xsl:template>
</xsl:stylesheet>
```

> Esqueleto **não testado** neste repositório — valide sempre com `--test-only`. Cuidado: o resultado do harvester com `combineRecords=false` é um arquivo por registro, mas o envelope OAI/`<record>` pode variar; ajuste o `match` (`marc:record`) e o caminho de `//identifier` após inspecionar um arquivo real.

**Abordagem B — SolrMarc (recomendada para MARC "puro"):** coleta com `combineRecords = true` e usa o mapeamento nativo `marc.properties` (muito mais completo que o do livro: autor com relatores, formatos, números de chamada, facetas de assunto 6XX, ISBN/ISSN, etc.).

```ini
[KOHA]
url               = https://acervo.enap.gov.br/cgi-bin/koha/oai.pl
metadataPrefix    = marcxml
combineRecords    = true
combineRecordsTag = <collection>
idSearch[]        = "/^oai:acervo.enap.gov.br:/"
idReplace[]       = "koha-"
```

```bash
php harvest/harvest_oai.php KOHA
harvest/batch-import-marc.sh KOHA          # lê local/harvest/KOHA/*.xml, importa com SolrMarc
```

Customizações locais em `local/import/marc_local.properties` (sobrescreve/estende `marc.properties`), por exemplo:

```properties
institution = "ENAP"
collection  = "Biblioteca Graciliano Ramos"
format      = custom, getFormats, format_map.properties, unique   ; já é o padrão
```

Para tipo de item Koha (942$c) em `format`, crie um mapa `local/import/translation_maps/koha_itemtype_map.properties`:

```properties
L = Livro
C = Livro Consulta
R = Livro Referência
E = Livro Especial
G = Livro Geral
VG = Vídeo
S = Periódico
T = Tese
```

```properties
format = 942c, koha_itemtype_map.properties
```

**Integração de circulação (opcional):** com `[Catalog] driver = KohaRest` (ou `Koha`) o VuFind mostra disponibilidade/reservas/renovações em tempo real a partir do Koha — ver `config/vufind/KohaRest.ini`.

### 5.5 ProQuest e Ebook Central

Fornecem registros MARCXML. No livro, os registros do **Ebook Central** foram carregados **no Koha** da ENAP e chegaram ao VuFind pelo mesmo fluxo do Koha (§5.4) — por isso a coleção "Ebook Central" é "proveniente do Koha". A ProQuest também seguiu o fluxo MARCXML. Alternativa: importar o arquivo MARC fornecido diretamente com `import-marc.sh arquivo.mrc` e uma coleção própria em `marc_local.properties`.

---

## 6. Resumo de arquivos por fonte

| Fonte                 | Seção `oai.ini` | `metadataPrefix` | `.properties`              | XSLT / mapeamento          | Existe no repo?  |
| --------------------- | --------------- | ---------------- | -------------------------- | -------------------------- | ---------------- |
| DSpace                | `[DSPACE]`      | `oai_dc`         | `import/dspace.properties` | `import/xsl/dspace.xsl`    | Sim              |
| DSpace DIM            | `[DSPACE]`      | `dim`            | `dspace-dim.properties`    | `dspace-dim.xsl`           | Sim              |
| OJS                   | `[OJS]`         | `oai_dc`         | `ojs.properties`           | `ojs.xsl`                  | Sim              |
| OJS (NLM)             | `[OJS]`         | `nlm`            | `nlm_ojs.properties`       | `nlm_ojs.xsl`              | Sim              |
| Omeka                 | `[OMEKA]`       | `oai_dc`         | `omeka.properties`         | `omeka.xsl`                | **Criar** (§5.3) |
| Koha                  | `[KOHA]`        | `marcxml`        | `koha.properties`          | `koha.xsl` **ou** SolrMarc | **Criar** (§5.4) |
| DOAJ / NDLTD / Intech | —               | `oai_dc`/etdms   | `doaj`, `ndltd`, `intech`  | `*.xsl`                    | Sim              |

---

## 7. Integração reversa (links para o VuFind)

Outros sistemas podem apontar para o VuFind (livro §5.2):

```
Registro: http://SERVIDOR/vufind/Record/<id-do-registro>
Busca:    http://SERVIDOR/vufind/Search/Results?type=<tipo>&lookfor=<consulta>
```

Valores válidos de `type` estão em `searchspecs.yaml` (ex.: `AllFields`, `Title`, `Author`, `Subject`, `ISN`). Para embutir uma caixa de busca em outro site, copie o `<form method="get" action="/vufind/Search/Results">` da página inicial, ajuste o `action` para a URL absoluta do VuFind e, para fixar um tipo, adicione `<input type="hidden" name="type" value="Title">`.

O VuFind também expõe uma API REST (`module/VuFindApi`, documentada via Swagger UI) e feeds OAI-PMH próprios (`/OAI/Server`) — habilite em `config.ini [OAI]` se quiser que o VuFind seja **provedor** de dados para terceiros.
