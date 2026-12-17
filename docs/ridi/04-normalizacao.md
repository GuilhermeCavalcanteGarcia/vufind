# 4. Normalização dos dados

> **Status: propostas pendentes de aprovação.** As regras deste documento estão ativas no índice **local** de desenvolvimento, mas **nenhuma foi aprovada** pela equipe interna do Ibict. Cada regra tem um identificador (RIDI-01 a RIDI-47) e uma pergunta no [registro de decisões de metadados](../metadados/registro-de-decisoes.md), onde a equipe deve aprovar, alterar ou rejeitar. Até lá, nenhuma regra nova deve ser criada e as existentes não devem ser levadas para produção.
>
> Correspondência com o registro: identificação da fonte RIDI-01 a 04 · título 05–06 · autoria e papéis 07–13 · assuntos 14–17 · data 18–19 · idioma 20–21 · tipo 22–24 · resumo 25–26 · editora e programa 27–28 · identificadores e links 29–34 · arquivos e miniatura 35–38 · direitos e acesso 39–41 · não mapeados 42–47.

A normalização acontece em **duas camadas**:

1. **Na coleta** (`oai.ini`): identificador, injeção de dados do cabeçalho OAI no registro, limpeza de XML.
2. **Na transformação** (`local/import/xsl/ridi-xoai.xsl` + mapas em `local/import/translation_maps/`): conversão de cada campo do DSpace para o esquema do Solr do VuFind (`solr/vufind/biblio/conf/schema.xml`).

> Desde 14/12/2026 a coleta usa o formato `xoai` e o XSLT `ridi-xoai.xsl`. As regras abaixo foram definidas com o formato `dim` (`ridi-dim.xsl`) e transpostas para o `xoai` com resultado idêntico (validado registro a registro, [08 §8.5](08-migracao-xoai.md#85-validação-paridade-com-o-dim)); a regra de orientador e banca foi corrigida depois nos dois XSLT (§4.2). As tabelas usam a notação DSpace `esquema.elemento.qualificador` (ex.: `dc.contributor.advisor1`), que vale para os dois formatos; o caminho correspondente no `xoai` está em [08 §8.3](08-migracao-xoai.md#83-estrutura-do-xoai-e-como-o-xslt-a-lê). O `xoai` acrescenta links de arquivo e miniatura (§4.3, "Arquivos e miniatura").

O ponto de partida foi o XSLT de referência do VuFind, `import/xsl/dspace-dim.xsl`. Ele foi **testado sem alterações** sobre os registros do RIDI (`import-xsl.php --test-only`) e apresentou as falhas listadas em 4.2. O `ridi-dim.xsl` corrige cada uma delas, e o `ridi-xoai.xsl` reproduz as mesmas regras.

---

## 4.1 Camada de coleta

| Dado de origem | Problema | Normalização | Resultado |
| --- | --- | --- | --- |
| `oai:ridi.ibict.br:123456789/147` | ID longo, com `:` e `/`, específico do host; risco de colisão com IDs de outras fontes | `idSearch`/`idReplace` | `ridi-123456789-147` |
| ID e `datestamp` só no `<header>` OAI | O XSLT processa apenas o bloco `<metadata>` | `injectId`, `injectDate` | `<identifier>`, `<datestamp>` dentro do `<dim:dim>` |
| Coleção como código (`col_123456789_508`) | Código opaco para o usuário | `injectSetSpec` + `injectSetName` | `<setName>Teses e Dissertações do PPGCI IBICT-UFRJ</setName>` |
| Possíveis caracteres de controle no XML | Quebram o parser e interrompem a coleta | `sanitize = true` | XML válido |
| Registros com `status="deleted"` | Não têm metadados | Tratamento nativo do harvester | Arquivo `.delete` → `batch-delete.sh` remove do Solr |

---

## 4.2 Falhas do XSLT padrão (`dspace-dim.xsl`) nos dados do RIDI

Resultado de `--test-only` com o XSLT padrão sobre o registro `ridi-123456789-147`:

| Falha | Causa | Impacto |
| --- | --- | --- |
| **Nenhum campo `author`** | O XSLT lê autor só de `dc.contributor.author`; o RIDI usa **`dc.creator`** | 98 de 98 registros sem autor: sem busca por autor, sem faceta de autor, sem autor na exibição |
| Orientadores e banca ignorados | O XSLT só conhece `contributor.other` e `contributor.editor` | Perda de informação essencial em teses/dissertações (38 registros) |
| `language = "por"` | O XSLT só lê `dc.language.iso` e mapeia ISO 639-**1**; o RIDI usa `dc.language` com ISO 639-**2** e texto livre | Faceta de idioma com código cru, sem tradução na interface |
| `institution = "My University"`, `collection = "DSpace"` | Valores de exemplo do arquivo `.properties` padrão | Facetas com valores sem sentido |
| `publisher` podia receber `"Brasil"` | `dim:field[@element='publisher']` casa também `publisher.country`, `.program`, etc. | Editora errada |
| `format`: `Artigo` e `Artigo de Periódico` separados | Sem normalização de tipo | Faceta "Formato" fragmentada |
| `url` em `http://` | Valor original | Link sem HTTPS |
| Só `description.abstract` | Ignora `description.resumo` (resumo em português das teses) | Perda do resumo em pt |
| Volume/fascículo/página ignorados | O XSLT procura `relation.ispartofvolume`/`relation.requires`; o RIDI usa `dc.citation.*` | Citação incompleta |

Além disso, a primeira versão do XSLT novo (que gerava um `description` por resumo) teve **65 de 98 registros rejeitados pelo Solr**:

```
ERROR: [doc=ridi-123456789-100] multiple values encountered for non multiValued field description
```

Na coleta completa (14/12/2026) apareceram mais dois defeitos, desta vez do **próprio `ridi-dim.xsl`**, que a amostra de 98 registros não revelava ou que passaram despercebidos. Ambos foram corrigidos nos dois XSLT:

| Defeito | Causa | Impacto (1.252 registros) |
| --- | --- | --- |
| **ORCID exibido como nome de orientador ou de membro da banca** | A regra pegava todo qualificador que começa com `advisor`/`referee` e não contém `Lattes`; `advisor1ID` e `referee2ID` (URLs `https://orcid.org/...`) passavam | 2 registros com URLs do ORCID listadas como pessoas |
| **Coorientador exibido como "Orientador"** | `advisor-co1` também começa com `advisor` | 121 coorientadores em 120 registros |

Regra corrigida: o qualificador, **sem os dígitos**, deve ser exatamente `advisor`, `advisor-co` ou `referee` (`translate(@qualifier, '0123456789', '')`).

No `schema.xml`, `description` é **monovalorado** (diferente de `author`, `topic`, `language`, `format`, `url`, que são multivalorados). Os campos `container_title` e `author_sort` também são monovalorados e por isso recebem só o primeiro valor.

---

## 4.3 Regras de normalização propostas (`ridi-xoai.xsl` e `ridi-dim.xsl`)

> Regras **em vigor no índice local, pendentes de aprovação** ([registro de decisões](../metadados/registro-de-decisoes.md#2-decisões-por-tema)). As marcadas como novas em 14/12 (coorientador `ths-co`, rótulo "Membro da banca", `fra` → `fre`, arquivos e miniatura) foram introduzidas sem consulta à equipe.

### Identificação e procedência

| Campo Solr | Origem | Regra |
| --- | --- | --- |
| `id` | `<identifier>` injetado | Valor já normalizado na coleta (`ridi-123456789-1022`) |
| `record_format` | fixo | `dspace` → o VuFind usa o driver `SolrDefault` para exibir |
| `institution` | parâmetro `institution` do `.properties` | `Ibict` |
| `building` | parâmetro `building` | `RIDI` — identifica a **fonte**; aparece na faceta padrão "Biblioteca" (`facets.ini`, `building = Library`) e permite filtrar/remover só os registros do RIDI quando houver outras fontes |
| `collection` | `<setName>` precedido de `<setSpec>` que começa com `col_` | Nome legível da coleção DSpace. Comunidades (`com_`) são descartadas para não duplicar a informação |
| `first_indexed`, `last_indexed` | `<datestamp>` injetado + tabela `change_tracker` do banco | *Change tracking* do VuFind (`change_tracking_date_tag_name = "datestamp"`). `first_indexed` = data da **1ª indexação no VuFind**; `last_indexed` = data da última indexação em que o registro **mudou** (o VuFind compara o `datestamp` com o da importação anterior). Não são cópias do `datestamp`. Permitem "Novos itens" |
| `allfields` | todos os valores de metadados não vazios | Inclui os campos sem destino específico (Lattes, CNPq, programa, país…), que continuam **pesquisáveis** pela busca geral. No `xoai`, os blocos `bundles`, `others`, `repository` e `license` ficam de fora (nomes de arquivo, checksums, licença em base64) |

### Título

| Campo Solr | Origem | Regra |
| --- | --- | --- |
| `title`, `title_short`, `title_full` | `dc.title` (sem qualificador), 1º valor | `normalize-space` (remove espaços/quebras extras) |
| `title_sort` | idem | Remove artigo inicial (`VuFind::stripArticles`) e põe em minúsculas sem acento (`titleSortLower`) → ordenação alfabética correta |
| `title_alt` | `dc.title.alternative` | Título em outro idioma, multivalorado |

### Autoria

| Campo Solr | Origem | Regra |
| --- | --- | --- |
| `author` | `dc.creator` (sem qualificador) **e** `dc.contributor.author` | Ambos aceitos (compatível com outros DSpace). `dc.creator.Lattes` é excluído por ter qualificador |
| `author_sort` | 1º autor | Ordenação por autor |
| `author2` + `author2_role = ths` | `dc.contributor.advisor`, `advisor1..N` | Orientadores. `ths` = *Thesis advisor* (código de relator MARC); a interface exibe **"Orientador"** (`languages/CreatorRoles/pt-br.ini`) |
| `author2` + `author2_role = ths-co` | `dc.contributor.advisor-co1..N` | Coorientadores. `ths-co` é um **código local** (a lista MARC de relatores não tem coorientador); a interface exibe **"Coorientador"** (`local/languages/CreatorRoles/pt-br.ini`; em inglês, "Thesis co-advisor") |
| `author2` + `author2_role = dgc` | `dc.contributor.referee1..N` | Membros de banca. `dgc` = *Degree committee member*; o rótulo padrão ("Membro da comissão de título") foi sobrescrito para **"Membro da banca"** em `local/languages/CreatorRoles/pt-br.ini` |
| `author2` + `author2_role = -` | `dc.contributor` sem qualificador e `contributor.other` | Demais contribuidores, sem papel definido |
| `author_corporate` | `dc.contributor.editor` | Mantido do XSLT original |

Os campos `advisor1Lattes`, `advisor1ID`, `referee1Lattes`, `referee2ID` etc. **começam com o mesmo prefixo** do qualificador e contêm URLs (Lattes, ORCID). Para excluí-los, o qualificador sem os dígitos deve ser exatamente `advisor`, `advisor-co` ou `referee`. A primeira versão excluía só `Lattes` e deixava passar o ORCID (§4.2). `author2` e `author2_role` são gerados em pares, na mesma ordem, como o VuFind espera.

### Assunto

| Campo Solr | Origem | Regra |
| --- | --- | --- |
| `topic`, `topic_facet` | `dc.subject` (sem qualificador), `dc.subject.alternative`, `dcterms.subject` | **Remove duplicatas** dentro do registro (ex.: "Ciência da informação" aparecia 2 vezes no registro 1022). Termos em pt e en são mantidos (ambos ajudam a busca) |
| — | `dc.subject.cnpq` | **Não** vai para `topic`: é classificação de área (CNPq), não palavra-chave, e misturá-la poluiria a faceta de assunto. Fica em `allfields` |

### Data

| Campo Solr | Origem | Regra |
| --- | --- | --- |
| `publishDate`, `publishDateRange`, `publishDateSort` | `dc.date.issued` | Apenas o **ano** (4 primeiros caracteres), e só se tiver 4 caracteres. `2018-04-16` → `2018`. Necessário para a faceta de intervalo de anos e a ordenação |
| — | `dc.date.accessioned`, `dc.date.available` | Datas administrativas do DSpace; ficam só em `allfields` |

### Idioma

Normalização em dois passos, com `VuFind::mapString` encadeado:

```
dc.language  ──ridi_language_map──►  ISO 639-2  ──language_map (do VuFind)──►  nome
"Português"          →                  "por"            →                    "Portuguese"
"por"                →                  "por"            →                    "Portuguese"
"spa"                →                  "spa"            →                    "Spanish"
```

- `ridi_language_map.properties` (local) converte texto livre e códigos de 2 letras (`Português`, `pt_BR`, `pt`, `Inglês`, `en`, `Espanhol`, `es`, `Francês`, `fr`) para ISO 639-2. Valores desconhecidos passam sem alteração.
- Também converte códigos ISO 639-2/**T** para 639-2/**B**, que é o que o `language_map` do VuFind conhece: `fra` → `fre` e `deu` → `ger`. Isso foi incluído após a coleta completa, que trouxe 4 registros com `fra` exibidos sem tradução.
- `language_map.properties` (do VuFind) converte ISO 639-2 para o nome em inglês, que é a **chave de tradução** usada pelo VuFind: a interface em pt-br exibe "Português".
- Lê `dc.language` com e sem qualificador (inclui `dc.language.iso`).

### Tipo de documento

| Campo Solr | Origem | Regra |
| --- | --- | --- |
| `format` | `dc.type` (sem qualificador) | `ridi_type_map.properties` |

| Valor no RIDI | Valor indexado |
| --- | --- |
| Artigo, Artigo de Periódico, Artigo de periódico, artigo | **Artigo** |
| Trabalho apresentado em evento, Trabalho de evento | **Trabalho em evento** |
| Capitulo de livro | Capítulo de livro |
| dissertação / tese | Dissertação / Tese |
| demais (Livro, Apresentação…) | sem alteração |

### Editora, resumo, periódico e identificadores

| Campo Solr | Origem | Regra |
| --- | --- | --- |
| `publisher` | `dc.publisher` **sem qualificador** | `.country`, `.initials`, `.program`, `.department` ficam fora (só em `allfields`) |
| `description` | `dc.description.resumo` + `dc.description.abstract` | **Concatenados em um único valor** (campo monovalorado), separados por linha em branco, com o **resumo em português primeiro** |
| `container_title` | `dc.relation.ispartof` (1º) | Periódico ou evento |
| `container_volume` / `container_issue` / `container_start_page` | `dc.citation.volume` / `.issue` / `.spage` | Dados da citação |
| `isbn`, `issn` | `dc.identifier.isbn`, `.issn` | Todos os valores |
| `url` (1º valor) | `dc.identifier.uri` | `http://ridi.ibict.br/` → `https://ridi.ibict.br/` (outros hosts sem alteração) |
| `work_keys_str_mv` | título + autores (`dc.creator`) | Chaves de obra do VuFind (agrupa versões da mesma obra); no XSLT padrão eram calculadas sem autor |

### Arquivos e miniatura (só no `xoai`): RIDI-35 a RIDI-38, propostas de 14/12 não aprovadas

| Campo Solr | Origem | Regra |
| --- | --- | --- |
| `url` (valores seguintes) | `bundles/bundle[name=ORIGINAL]/bitstreams/bitstream` | Um link por arquivo com política `READ` para o grupo `Anonymous`. O link é reconstruído a partir do UUID: `https://ridi.ibict.br/server/api/core/bitstreams/<uuid>/content` (entrega o arquivo; o `/bitstreams/<uuid>/download` do `xoai`, em `ridi.prod.ibict.br`, é uma página HTML). Base configurável em `bitstream_base_url` |
| `thumbnail` | `bundles/bundle[name=THUMBNAIL]`, 1º arquivo público | Mesmo formato de link; o VuFind exibe como capa |
| — | `others/access-status` | Não indexado. Conferência: os 1.248 `open.access` são exatamente os registros com link de arquivo; os 4 `metadata.only` (incluindo o embargado) ficam só com o handle |

Detalhes e verificação em [08 §8.4](08-migracao-xoai.md#84-links-de-arquivo-e-miniatura).

### Campos não mapeados (ficam apenas em `allfields`)

`dc.creator.Lattes`, `*.advisorNLattes`, `*.refereeNLattes`, ORCID (`dc.creator.ID`, `*.advisorNID`, `*.refereeNID`), `dc.subject.cnpq`, `dc.publisher.program`, `.department`, `.country`, `.initials`, `dc.identifier.citation`, `dc.identifier.doi`, `dc.rights`, `dc.date.accessioned/available`, `dc.knowledgearea.cnpq`.

Não há campo equivalente no esquema padrão do VuFind. Se algum deles virar requisito (ex.: faceta por **programa de pós-graduação** ou link para o **DOI**), será preciso usar campos dinâmicos do Solr (`*_str_mv`) e ajustar facetas/templates (ver [07-pendencias.md](07-pendencias.md)).

---

## 4.4 Exemplo completo: antes e depois

Registro `oai:ridi.ibict.br:123456789/1022` (dissertação).

**Origem (notação DIM, mais compacta; os mesmos valores em `xoai` estão em [08 §8.3](08-migracao-xoai.md#83-estrutura-do-xoai-e-como-o-xslt-a-lê), trechos):**

```xml
<identifier>ridi-123456789-1022</identifier>                       <!-- injetado -->
<setSpec>col_123456789_508</setSpec>
<setName>Teses e Dissertações do PPGCI IBICT-UFRJ</setName>          <!-- injetado -->
<dim:field element="creator">Gonçalves, Jéssica dos Santos</dim:field>
<dim:field element="creator" qualifier="Lattes">http://lattes.cnpq.br/0626741825661121</dim:field>
<dim:field element="contributor" qualifier="advisor1">Souza, Rosali Fernandez de</dim:field>
<dim:field element="contributor" qualifier="advisor1Lattes">http://lattes.cnpq.br/1722582102636346</dim:field>
<dim:field element="contributor" qualifier="referee1">Sales, Rodrigo de</dim:field>
<dim:field element="date" qualifier="issued">2018-04-16</dim:field>
<dim:field element="identifier" qualifier="uri">http://ridi.ibict.br/handle/123456789/1022</dim:field>
<dim:field element="language">por</dim:field>
<dim:field element="publisher">Instituto Brasileiro de Informação em Ciência e Tecnologia/Universidade Federal do Rio de Janeiro</dim:field>
<dim:field element="publisher" qualifier="country">Brasil</dim:field>
<dim:field element="publisher" qualifier="program">Programa de Pós-Graduação em Ciência da Informação</dim:field>
<dim:field element="subject">Ciência da informação</dim:field>
<dim:field element="subject">Organização do conhecimento</dim:field>
<dim:field element="subject">Ciência da informação</dim:field>                <!-- repetido -->
<dim:field element="subject" qualifier="cnpq">Ciência da informação</dim:field>
<dim:field element="type">Dissertação</dim:field>
```

**Com o XSLT padrão (`dspace-dim.xsl`):** sem `author`, sem orientador/banca, `institution=My University`, `collection=DSpace`, `language=por`, `url=http://…`.

**Com `ridi-xoai.xsl` (documento Solr, trechos):**

```xml
<field name="id">ridi-123456789-1022</field>
<field name="institution">Ibict</field>
<field name="building">RIDI</field>
<field name="collection">Teses e Dissertações do PPGCI IBICT-UFRJ</field>
<field name="title">Geociências como área do conhecimento no Brasil</field>
<field name="title_sort">geociencias como area do conhecimento no brasil</field>
<field name="author">Gonçalves, Jéssica dos Santos</field>
<field name="author2">Souza, Rosali Fernandez de</field>   <field name="author2_role">ths</field>
<field name="author2">Sales, Rodrigo de</field>           <field name="author2_role">dgc</field>
<field name="author2">Marques, Luana Farias Sales</field> <field name="author2_role">dgc</field>
<field name="topic">Ciência da informação</field>         <!-- uma vez só; CNPq não entra -->
<field name="topic">Organização do conhecimento</field>
<field name="publishDate">2018</field>
<field name="language">Portuguese</field>
<field name="publisher">Instituto Brasileiro de Informação em Ciência e Tecnologia/Universidade Federal do Rio de Janeiro</field>
<field name="format">Dissertação</field>
<field name="description">A organização do conhecimento é utilizada... (pt)

Knowledge organization is used to support... (en)</field>
<field name="url">https://ridi.ibict.br/handle/123456789/1022</field>
<field name="url">https://ridi.ibict.br/server/api/core/bitstreams/4bde58d6-628b-4813-a481-b1f4bf3d118d/content</field>  <!-- PDF -->
<field name="thumbnail">https://ridi.ibict.br/server/api/core/bitstreams/8c0fe069-15b0-4aa6-9a47-e8b1f124474d/content</field>
<field name="first_indexed">2026-12-11T13:21:23Z</field>  <!-- 1ª indexação no VuFind (coleta dim de 11/12) --> 
```

---

## 4.5 Como testar uma regra

```bash
# mostra o documento Solr gerado, sem gravar no índice
docker compose exec -u www-data web sh -c \
  "cd import && php import-xsl.php --test-only ../local/harvest/RIDI/processed/<arquivo>.xml ridi-xoai.properties"
```

Alterações em `ridi-xoai.xsl` ou nos mapas só valem para registros **reimportados** (ver [05-importacao-e-resultados.md](05-importacao-e-resultados.md#56-reimportar)).
