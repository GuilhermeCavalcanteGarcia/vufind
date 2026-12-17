# Adicionando Funcionalidades e Customizações

> Baseado no Capítulo 4 (facetas, busca, AlphaBrowse, hierarquias, re-indexação) e §2.5.4 (código e tema customizados) de `doc-vufinda.pdf`, conferido contra o VuFind **11.1.0** deste repositório.

Ver também: [architecture.md](architecture.md) · [integration.md](integration.md) · [debugging.md](debugging.md)

**Regra de ouro:** nunca altere arquivos do núcleo (`config/`, `module/`, `themes/`, `import/*.properties` padrão). Copie-os para `local/` (ou crie módulo/tema próprios) para que **upgrades** não sobrescrevam suas mudanças.

```bash
export VUFIND_HOME=/usr/local/vufind        # ou o caminho do repositório
export VUFIND_LOCAL_DIR=$VUFIND_HOME/local
mkdir -p $VUFIND_LOCAL_DIR/config/vufind $VUFIND_LOCAL_DIR/import/xsl $VUFIND_LOCAL_DIR/import/translation_maps
```

---

## 1. Criação de facetas

Uma faceta depende de um **campo de índice** no Solr que seja preenchido na importação. Três cenários (livro §4.1):

1. o campo já existe no Solr e contém os dados desejados;
2. o campo não existe e os dados podem ser indexados diretamente;
3. o campo não existe e os dados são **codificados** e precisam ser traduzidos.

### 1.1 Campo já existe (caso mais simples)

Edite `local/config/vufind/facets.ini` (copie o padrão de `config/vufind/facets.ini` primeiro). Formato: `campo_solr = "Rótulo exibido"`; a **ordem** das linhas é a ordem de exibição.

```ini
[Results]
collection       = "Coleção"
format           = "Tipo de Material"
author_facet     = "Autor"
language         = "Idioma"
topic_facet      = "Assunto"
publishDateRange = "Ano de Publicação"     ; faceta de intervalo (DateRangeField)
;institution     = Institution             ; comente com ";" o que não for usar
;building        = Library
```

Outras seções relevantes do arquivo: `[ResultsTop]` (facetas no topo), `[Advanced]` (filtros na busca avançada), `[HomePage]`, `[CheckboxFacets]` (filtros tipo caixa de seleção), `[SpecialFacets]` (`dateRange[]`), `[Results_Settings]` (`facet_limit`, `showMore`).

Rótulos traduzíveis: o valor entre aspas pode ser uma chave de `languages/*.ini` (ex.: `adv_search_year`).

> **Cuidado (livro §4.1.1):** se o campo citado não existir no Solr ou o `.ini` tiver erro de sintaxe, a **caixa de busca pode sumir**. Valide conforme [debugging.md](debugging.md) §3.3.

### 1.2 Faceta sobre registros XML (oai_dc, DIM...) — livro §4.2

**(a) Campo existe no Solr** — basta mapeá-lo no XSLT/`.properties`. Exemplo: facetar por coleção (valor estático vindo do `.properties`).

```ini
; local/import/transforma.properties
[General]
xslt = transforma.xsl
[Parameters]
collection = "Coleção Vufind"
```

```xml
<!-- local/import/xsl/transforma.xsl (trecho dentro do <doc>) -->
<xsl:param name="collection">Coleção Vufind</xsl:param>
...
<field name="collection"><xsl:value-of select="$collection"/></field>
```

O conteúdo também pode ser dinâmico, derivado do XML (por exemplo, `dc:type` → `format`).

**(b) Campo NÃO existe no Solr** — declare-o no schema (§1.4) e preencha-o no XSLT; depois adicione-o ao `facets.ini`.

```xml
<field name="serie_facet"><xsl:value-of select="normalize-space(//dc:relation)"/></field>
```

### 1.3 Faceta sobre registros MARC21 — livro §4.1.2–4.1.3

O mapeamento MARC → Solr está em `import/marc.properties` (uma linha por campo; `campo = tag+subcampos`, `:` separa fontes, `[0-1]` posição de byte, `, first` só o primeiro valor). **Copie para `local/import/marc_local.properties`** (que é lido depois e sobrescreve) em vez de editar o original — o livro recomenda `local/import/marc.properties`; no 11.x o arquivo de overrides é o `marc_local.properties` (ver `solr.indexer.properties = marc.properties, marc_local.properties` em `import.properties`).

**Sem normalização** — dados dos subcampos `a`,`b` de 655 e `v` de 650/600/651 num campo novo:

```properties
; local/import/marc_local.properties
IndiceNovo = 655ab:650v:600v:651v
```

**Com tradução** — códigos de 2 letras do campo 048 convertidos em texto:

```properties
; local/import/translation_maps/instrument_map.properties
ka = Piano
kb = Organ
kc = Harpsichord
kd = Clavichord
```

```properties
; local/import/marc_local.properties   (048a, bytes 0-1, traduzidos pelo mapa)
instrument_facet = 048a[0-1], instrument_map.properties
```

### 1.4 Declarar o novo campo no `schema.xml`

Arquivo: `solr/vufind/biblio/conf/schema.xml` (seção `<fields>`). Esse arquivo faz parte do diretório do Solr empacotado — **mantenha cópia versionada das suas alterações** e reaplique após upgrades.

```xml
<field name="IndiceNovo" type="textFacet" indexed="true" stored="true" multiValued="true" termVectors="true"/>
<field name="serie_facet" type="textFacet" indexed="true" stored="true" multiValued="true" termVectors="true"/>
```

Tipos usuais: `textFacet` (facetas textuais normalizadas), `string` (valor exato, ordenação), `text` (busca com stemming), `textProper`, `isn`, `date`.

### 1.5 Reiniciar e reindexar

Campo **novo** no schema → reiniciar o Solr; campo **preenchido de forma nova** → reimportar:

```bash
./solr.sh restart
# reimportar as fontes (XML já processado volta para a pasta da fonte):
cd local/harvest/DIRCOLETADO && mv processed/* . 
cd $VUFIND_HOME/harvest && sh batch-import-xsl.sh DIRCOLETADO minhasConfigs.properties
# MARC:
$VUFIND_HOME/import-marc.sh /caminho/registros.mrc
```

Procedimento completo de reindexação total: [debugging.md](debugging.md) §3.4. Por fim, adicione a faceta ao `facets.ini` (§1.1).

### 1.6 Tradução do rótulo

Para exibir o rótulo em vários idiomas, crie a chave nos arquivos de `languages/` e use-a no `facets.ini` (ou use o comando `php public/index.php language/addusingtemplate ...`).

---

## 2. Modificação da busca

### 2.1 Tipos de busca na caixa (rótulos) — `searches.ini`

Por padrão a caixa oferece: Todos os campos, Título, Autor, Assunto, Número de chamada, ISBN/ISSN e Tag (livro §4.4; o livro menciona "Área/Cota", que corresponde a `CallNumber`).

```bash
cp config/vufind/searches.ini     local/config/vufind/searches.ini
cp config/vufind/searchspecs.yaml local/config/vufind/searchspecs.yaml
```

> Atalho: em vez de copiar o arquivo inteiro, crie um `searches.ini` local enxuto com `[Parent_Config]` apontando para o padrão e só as seções que muda (ver [architecture.md](architecture.md) §4.3).

```ini
; local/config/vufind/searches.ini
[Basic_Searches]
AllFields = "Todos os campos"
Title     = "Título"
Author    = "Autor"
Subject   = "Assunto"
Tipo      = "Tipo"            ; novo — precisa existir em searchspecs.yaml
;CallNumber = "Call Number"   ; removido

[Advanced_Searches]
AllFields = adv_search_all
Title     = adv_search_title
Author    = adv_search_author
Subject   = adv_search_subject
Tipo      = "Tipo"
publisher = adv_search_publisher
year      = adv_search_year
```

- `[Basic_Searches]` = opções da **caixa de busca simples**.
- `[Advanced_Searches]` = campos da **busca avançada** (permite lógica booleana entre campos).
- Para **excluir** um tipo, remova/comente a linha na seção correspondente.

### 2.2 Campos consultados e pesos — `searchspecs.yaml`

Para cada tipo de busca, defina os campos Solr consultados (sintaxe Dismax/eDismax). O nome da chave (`Tipo`) deve coincidir com o de `searches.ini`.

```yaml
# local/config/vufind/searchspecs.yaml  (na seção "These searches use Dismax when possible")
Tipo:
  DismaxFields:
    - format^10        # ^peso: influencia a relevância
  DismaxHandler: edismax

Author:
  DismaxFields:
    - author^100
    - author2
    - author_additional
    - author_corporate
  DismaxHandler: edismax
```

Requisitos e armadilhas:

- O campo precisa estar **mapeado no Solr** (existir no `schema.xml` e ser preenchido na importação) — veja o Quadro 3.4 em [integration.md](integration.md) §4.4.
- O YAML usa **espaços** (nunca TAB).
- Se mudar a **forma** do campo no `schema.xml`, reindexe.
- O livro (ENAP, §6.13.3) **removeu "Área/Cota" e incluiu "Tipo"** mapeado ao campo `format`, porque o tipo tem peso maior no filtro das buscas.

### 2.3 Busca na página inicial e comportamento

`searchbox.ini` define a composição da caixa (tipos combinados, alphabrowse na caixa: `General/includeAlphaBrowse`). `config.ini [Site] defaultSearchBackend`, `[Index]` e `searches.ini [General]` (`default_handler`, `default_sort`, `default_limit`) ajustam o padrão.

---

## 3. Navegação alfabética (AlphaBrowse)

Fornece navegação alfabética por **autor, título, assunto** e número de chamada, com referências cruzadas extraídas de dados de autoridade. Requer um passo extra após indexar: construir os bancos de navegação.

```bash
cd $VUFIND_HOME
./index-alphabetic-browse.sh
```

O script (usa Java e `import/browse-indexing.jar`) lê o índice Solr (`biblio` e, se existir, `authority`) e gera um `*_browse.db` (SQLite) por tipo (`title`, `author`, `topic`, `lcc`, `dewey`) no diretório do índice do Solr.

Pontos práticos:

- **Reexecute sempre que novos registros forem indexados** (coloque no cron depois da importação — ver [execution.md](execution.md) §5), senão a navegação fica defasada.
- Se o VuFind apresentar problemas após rodar o script, **reinicie o Solr** (`./solr.sh restart`).
- Defina os tipos exibidos em `config.ini`:

```ini
[AlphaBrowse]
page_size = 20

[AlphaBrowse_Types]
topic  = "By Topic"
author = "By Author"
title  = "By Title"
lcc    = "By Call Number"
;dewey = "By Call Number"
```

- Os campos de origem são `topic_browse`, `author_browse`, `title_fullStr`/`title_sort`, `callnumber-raw`... — registros XML precisam preenchê-los (ex.: `author_browse` é copiado de `author`/`author2` no schema).
- Acesso na interface: `http://SERVIDOR/vufind/AlphaBrowse/Home`.
- Para a visão de coleções em modo alfabético (`[Collections] browseType = Alphabetical`), o banco do AlphaBrowse **precisa** estar atualizado.

---

## 4. Hierarquias e coleções

Útil para organizar registros por coleção/comunidade (DSpace) ou periódico → artigos (OJS).

Campos Solr a preencher na importação (livro §4.5): `hierarchytype` (geralmente em branco → driver padrão), `hierarchy_top_id`/`hierarchy_top_title`, `hierarchy_parent_id`/`hierarchy_parent_title`, `is_hierarchy_id`/`is_hierarchy_title`, `hierarchy_sequence`, `hierarchy_browse`, `title_in_hierarchy` (opcional).

Configuração (`config.ini`, `Collection.ini`, `HierarchyDefault.ini`):

```ini
[Hierarchy]
simpleContainerLinks = true      ; periódico<->artigos sem árvore completa
[Collections]
collections = true
browseType  = Alphabetical       ; ou Solr facet (padrão); exige AlphaBrowse atualizado
```

- `link_type` em `Collection.ini [Collections]`: `Top` | `All` | `None`.
- *Links simples* exigem: registro-contêiner com `is_hierarchy_id`; filhos com `hierarchy_parent_id` + `container_title` (e opcional `container_reference`).
- `hierarchy_browse` = `Título{{{_ID_}}}ID` (delimitador configurável).
- Pré-gerar árvores para desempenho: `php util/createHierarchyTrees.php`. Hierarquias pedem `memory_limit` maior.

---

## 5. Módulos e temas customizados (sem tocar o núcleo)

### 5.1 Módulo PHP local

O `install.php` pode criar um módulo próprio a partir do modelo `module/VuFindLocalTemplate`:

```bash
php install.php                      # responda ao prompt "What module name would you like to use?"
```

Resultado: `module/<NomeDoModulo>/` com `Module.php`, `config/module.config.php` e `README.txt`. Ative-o em `local/httpd-vufind.conf`:

```apache
SetEnv VUFIND_LOCAL_MODULES NomeDoModulo
```

(vários separados por vírgula). No `module.config.php` você **sobrescreve ou adiciona** serviços, controllers, record drivers, tabs, etc., usando os *plugin managers* do VuFind, sem editar o núcleo. O console tem geradores que automatizam o boilerplate:

```bash
php public/index.php generate/extendclass       # estende uma classe do núcleo no módulo local
php public/index.php generate/extendservice     # estende um serviço registrado
php public/index.php generate/plugin            # novo plugin (record driver, ajax handler...)
php public/index.php generate/staticroute       # nova rota estática
php public/index.php generate/dynamicroute
php public/index.php generate/recordroute
php public/index.php generate/nontabrecordaction
php public/index.php generate/theme             # novo tema
php public/index.php generate/thememixin        # novo mixin de tema
```

(use `--help` em cada um para ver os argumentos.)

Casos de uso típicos nesta integração:

- **Record driver próprio** por fonte (`record_format = ojs`/`omeka`/`koha`): estende `SolrDefault`/`SolrMarc` e ajusta exibição de campos (ex.: link para o item original em `url`, exibir `container_title`).
- **Funções XSLT próprias**: crie uma classe com métodos estáticos públicos num namespace PHP e registre no `.properties`:
  ```ini
  custom_class[] = \MeuModulo\XSLT\Import\Ibict
  truncate_custom_class = false
  ```
  e no XSLT: `php:function('\MeuModulo\XSLT\Import\Ibict::normalizaData', string(//dc:date))`.
- **ILS/serviços**: drivers novos em `ILS/Driver`.

### 5.2 Tema customizado

Temas ficam em `themes/<nome>/` (ou em um local de temas do módulo). Estrutura mínima (`themes/local_theme_example` serve de modelo):

```
themes/ibict/
├── theme.config.php        # 'extends' => 'sandal5' (herança)
├── css/ ou scss/           # estilos
├── images/
├── templates/              # templates .phtml que sobrescrevem os do tema pai
└── js/
```

```php
<?php // themes/ibict/theme.config.php
return [
    'extends' => 'sandal5',          // herda tudo; só sobrescreva o necessário
    'css' => ['ibict.css'],
    'js'  => [],
    'helpers' => ['factories' => [], 'aliases' => []],
];
```

Para criar um tema por comando: `php public/index.php generate/theme ibict`. Para **sobrescrever um template**, copie-o do tema pai mantendo o mesmo caminho relativo dentro de `templates/` (ex.: `templates/RecordTab/description.phtml`).

Ativação em `local/config/vufind/config.ini`:

```ini
[Site]
theme            = ibict
mobile_theme     = ibict          ; opcional
alternate_themes = ...            ; seleção por usuário (opcional)
```

Temas do núcleo (11.1): `bootstrap5` (mínimo), `sandal5` (padrão), `root` (base). O livro cita `bootstrap3`/`bootprint3`/`sandal` (versão 5); no 11.x use os `*5`.

- **Mixins** (`themes/local_mixin_example`) permitem acrescentar trechos reutilizáveis a qualquer tema.
- Compilar SCSS: `php public/index.php compile/theme ibict`.
- **Visualização do registro** (livro §6.13.1): o tema ENAP usou `view=accordion` para exibir o conteúdo do item (parâmetro `view` na URL/configuração de abas em `RecordTabs.ini`).
- **Coleções** em destaque, ordem por quantidade de registros e página inicial personalizada: via `facets.ini` (`[HomePage]`/`collection`) e templates.
- Responsividade: a base é Bootstrap (adaptável a celular), o que o livro destaca como boa prática W3C.

### 5.3 Customizações de configuração por instância

Para diferenças pequenas entre instâncias use `[Parent_Config]` (herdar de um `.ini` base) em vez de copiar o arquivo todo; para diferenças grandes, um **módulo e tema por instância** (livro §2.5.4).

---

## 6. Fluxo recomendado para uma nova funcionalidade

1. **Definir o campo/dado**: existe no `schema.xml`? Senão, declare-o (§1.4).
2. **Preencher na importação** (`xsl` + `.properties` ou `marc_local.properties`) e testar com `--test-only` ([debugging.md](debugging.md) §2.2).
3. **Reindexar** o necessário.
4. **Expor na interface**: faceta (`facets.ini`), busca (`searches.ini` + `searchspecs.yaml`), exibição (record driver/template).
5. **Cache/recarga**: limpar `local/cache` e recarregar o Apache.
6. **Registrar a mudança** (commit dos arquivos em `local/` e das cópias de `schema.xml`).
7. **Qualidade (se alterar PHP)**: `composer qa` (Phing QA), `vendor/bin/phpunit` nos testes do módulo, `php-cs-fixer` (`composer fix`).

Boas práticas: manter customizações apenas em `local/`; versionar `local/config`, `local/import` e o módulo/tema; documentar o prefixo de ID de cada fonte; reexecutar o AlphaBrowse e a otimização após cada importação em lote.
