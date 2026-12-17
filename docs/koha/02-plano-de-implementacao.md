# 2. Plano de implementação

> **Status: propostas pendentes de aprovação.** Todas as regras de conversão desta página (identificador, nomes da fonte, mapa de tipos de item com as renomeações, tratamento do idioma, da classificação e dos links) são **propostas** e não podem ser aplicadas antes do parecer da equipe interna do Ibict no [registro de decisões de metadados](../metadados/registro-de-decisoes.md) (decisões KOHA-01 a KOHA-17). O mapa de tipos (§2.3) depende da definição do **vocabulário único de tipos de documento** para RIDI + Koha ([pergunta P1](../metadados/registro-de-decisoes.md#3-perguntas-mais-importantes-em-ordem-de-prioridade)).

Passo a passo para colocar o catálogo Koha no VuFind local, seguindo o padrão já validado no RIDI: uma seção no `oai.ini`, um prefixo de ID próprio, propriedades e mapas da fonte em `local/`, e nenhuma alteração no núcleo.

> **Nada desta página foi aplicado ainda.** Os blocos de configuração são propostas prontas para copiar, que devem ser validadas no teste (§2.4). Não acrescente a seção `[KOHA]` ao `oai.ini` antes de começar o teste: `harvest_oai.php` sem argumento coleta **todas** as seções, e uma execução agendada passaria a coletar o Koha inteiro.

## Visão do fluxo

```
Koha (catalogo.biblioteca.ibict.br)          VuFind (local)
/cgi-bin/koha/oai.pl
        │  OAI-PMH ListRecords, metadataPrefix=marcxml (50 por página)
        ▼
harvest/harvest_oai.php KOHA     ── local/harvest/oai.ini [KOHA]
        │  1 arquivo MARCXML por registro (*.xml) + *.delete
        ▼
local/harvest/KOHA/
        │
        ▼
harvest/batch-import-marc.sh -p local/import/import_koha.properties KOHA
        │  SolrMarc: marc.properties + marc_koha.properties + mapas koha_*
        ▼
Solr core "biblio" (record_format = marc → driver SolrMarc)
        ▲
harvest/batch-delete.sh KOHA
```

Por que **SolrMarc** e não XSLT (as duas abordagens estão em [../integration.md §5.4](../integration.md)):

| | SolrMarc (`batch-import-marc.sh`) | XSLT (`batch-import-xsl.sh` + `koha.xsl`) |
| --- | --- | --- |
| Mapeamento MARC → Solr | Pronto e completo (`import/marc.properties`): autoria com papéis, assuntos, séries, datas, ISBN, notas | Tudo precisa ser escrito à mão |
| Exibição | Driver `SolrMarc`: registro completo, aba "Visão da equipe" com o MARC, `773` como "Publicado em", notas, sumário | Driver `SolrDefault` (exibição reduzida, como o RIDI) |
| Ajustes | `marc_koha.properties` sobrescreve só o necessário | Flexível, mas mais código |
| Validado no ambiente | Sim, com registros de exemplo ([../ridi/05 §5.7](../ridi/05-importacao-e-resultados.md#57-observação)) | Sim, no RIDI (DSpace) |

## 2.1 Coleta: `local/harvest/oai.ini`

```ini
; Koha - Catálogo da Biblioteca do Ibict
; Identify: granularidade YYYY-MM-DDThh:mm:ssZ, deletedRecord=persistent, sem sets
; IDs: oai:biblioteca.ibict.br:2008  ->  koha-2008  (2008 = biblionumber = 999 $c)
[KOHA]
url             = https://catalogo.biblioteca.ibict.br/cgi-bin/koha/oai.pl
metadataPrefix  = marcxml
idSearch[]      = "/^oai:biblioteca.ibict.br:/"
idReplace[]     = "koha-"
dateGranularity = auto
harvestedIdLog  = harvest.log
sanitize        = true
timeout         = 180
stopAfter       = 100      ; TESTE (ver nota abaixo): remover para a coleta completa
```

| Parâmetro | Por quê |
| --- | --- |
| `url` | Usar `/cgi-bin/koha/oai.pl`. A `baseURL` anunciada pelo `Identify` (`/opac/oai.pl`) responde 404 |
| `metadataPrefix = marcxml` | Registro MARC completo ([01 §1.2](01-analise-da-fonte.md#12-formatos-listmetadataformats)) |
| `idSearch`/`idReplace` | `oai:biblioteca.ibict.br:2008` → `koha-2008`. O ID normalizado é o que vai nos arquivos `.delete`, portanto **o `id` no Solr precisa ser exatamente `koha-<biblionumber>`** (§2.2) para o `batch-delete.sh` funcionar |
| **Sem `injectId`, `injectDate`, `injectSetSpec`** | Em MARCXML, os elementos injetados ficariam dentro do `<record>` MARC; o SolrMarc lê o ID do próprio MARC (`999 $c`). Também não há sets |
| `stopAfter = 100` | Verificado só ao fim de cada página. **Atenção:** o Koha entrega primeiro os ~3.400 excluídos (~70 páginas), e o limite conta excluídos e ativos juntos. Uma coleta de teste com `stopAfter` traria só `.delete`. Para o teste, use `--from` (§2.4) |

## 2.2 Propriedades do SolrMarc

O SolrMarc lê a lista de arquivos de propriedades em `solr.indexer.properties`. Para não afetar outras fontes MARC, o Koha usa um `import_koha.properties` próprio, passado com `-p`.

**`local/import/import_koha.properties`** (cópia de `local/import/import.properties` com uma linha diferente):

```properties
solr.core.name = biblio
solr.indexer.properties = marc.properties, marc_koha.properties
solr.hosturl = http://solr:8983/solr/biblio/update
solrmarc.path = /usr/local/vufind/import
marc.to_utf_8 = true
marc.permissive = true
marc.default_encoding = BESTGUESS
marc.include_errors = true
```

**`local/import/marc_koha.properties`** (sobrescreve só o necessário de `import/marc.properties`):

```properties
# ID: biblionumber (999 $c) com o mesmo prefixo do harvester ("koha-"),
# para casar com os arquivos .delete. O padrão do VuFind (001) é o número antigo do PHL.
id = 999c, first, (pattern_map.koha_id)
pattern_map.koha_id.pattern_0 = (.+)=>koha-$1

# Procedência (mesmo padrão do RIDI: institution = Ibict, building = fonte)
institution = "Ibict"
building = "Biblioteca do Ibict"
collection = "Catálogo da Biblioteca"

# Formato a partir do tipo de item do Koha. O leader do acervo (migrado do PHL)
# não corresponde ao material (ver 01 §1.6)
format = 942c, koha_itemtype_map.properties

# Idioma: 008/35-37 (041 quase não é usado). Códigos inválidos do 008 deslocado
# ("r d", "g d") não constam do language_map e devem ser descartados (confirmar no teste)
language = 008[35-37]:041a, language_map.properties
```

Pontos a conferir no teste e, se necessário, acrescentar:

| Campo | O que verificar | Opção |
| --- | --- | --- |
| `callnumber-*` | O padrão do VuFind interpreta `090`/`050` como **classificação LC**; o `090` do Koha contém **CDU** (`02:378.096`) | Se a faceta "Número de chamada" receber valores sem sentido, desativá-la para o Koha ou mapear a CDU para `dewey-*`/campo próprio |
| `publishDate` | Datas de `264 $c` em formas variadas (`[1990?]`, `c1985`, `[19--?]`) | O método padrão (`getDates`) trata `260` e `264`; conferir a faceta de ano |
| `topic` | `650 $9` é número de autoridade do Koha | O padrão usa só subcampos alfabéticos; não deve aparecer |
| `language` | Valores inválidos descartados? | Se não forem, criar `koha_language_map.properties` só com os códigos válidos |
| `first_indexed`/`last_indexed` | Desativados no padrão | Ativar (`getFirstIndexed(999c)`) se a equipe quiser "Novos itens" do Koha. Atenção: o rastreador usaria o `999 $c` sem prefixo como chave |

## 2.3 Mapas de tradução

> **Proposta não aprovada** (KOHA-09). Os nomes abaixo, inclusive "Anais de evento", são sugestões; o vocabulário final depende da pergunta P1 do [registro de decisões](../metadados/registro-de-decisoes.md).

**`local/import/translation_maps/koha_itemtype_map.properties`**, a partir da tabela do OPAC ([01 §1.7](01-analise-da-fonte.md#17-tipos-de-item-942-c)). Os nomes foram alinhados com o vocabulário já usado no RIDI (Livro, Tese, Artigo…) para que a faceta "Formato" seja única entre as fontes:

```properties
# 942 $c (tipo de item do Koha da Biblioteca do Ibict) -> format
# Tabela obtida do OPAC (opac-search.pl?advsearch=1) em 14/12/2026
1 = Áudio
2 = Catálogo
3 = Arquivo
4 = Anais de evento
5 = Imagem
6 = Jogo, Kit
7 = Livro
8 = Manuscrito
9 = Mapa
10 = Norma técnica
11 = Obra rara
12 = Outro
13 = Partitura
14 = Patente
15 = Peça de museu
16 = Periódico
17 = Planta e Projeto
18 = Projeto de pesquisa
19 = Relatório
20 = Documento eletrônico
21 = Tese
22 = Vídeo
23 = Braile
24 = Recurso da internet
25 = Software
95 = Obra de referência
ARTIGO = Artigo
FOL = Folheto
MT = Memória técnica
```

Decisões embutidas neste mapa, **pendentes de aprovação** ([KOHA-09](../metadados/registro-de-decisoes.md#27-tipo-de-documento)):

- `4` ("Evento" no Koha) virou **"Anais de evento"**. No RIDI, "Trabalho em evento" é o artigo apresentado; no Koha, o item é o volume de anais. Os analíticos do Koha (`773`) que forem trabalhos individuais continuariam como "Anais de evento", a menos que se use o leader/07 ou o `773` para distingui-los.
- Correções de grafia: "Video" → "Vídeo", "Doc. Eletrônico" → "Documento eletrônico".
- `21` ("Tese") não distingue tese de dissertação, ao contrário do RIDI.

## 2.4 Teste com poucos registros

O Koha entrega os excluídos primeiro, então `stopAfter` sozinho não serve. Use `--from` com uma data recente, que traz poucos registros e quase todos ativos:

```bash
# 0. criar import_koha.properties, marc_koha.properties e o mapa (§2.2, §2.3)
#    e acrescentar [KOHA] ao local/harvest/oai.ini (§2.1)

# 1. conferir quantos registros a data traz (só cabeçalhos)
curl -s "https://catalogo.biblioteca.ibict.br/cgi-bin/koha/oai.pl?verb=ListIdentifiers&metadataPrefix=marcxml&from=2026-12-01T00:00:00Z" \
  | grep -o '<header' | wc -l

# 2. coleta de teste (em 14/12/2026, "from=2026-12-01" trazia 716 registros, todos ativos)
docker compose exec -u www-data web php harvest/harvest_oai.php KOHA --from=2026-12-01T00:00:00Z

# 3. importar UM arquivo e conferir o documento no Solr
#    (o import-marc.sh não tem modo de teste como o --test-only do import-xsl.php;
#     para desfazer: delete por id, ou por "id:koha-*", ver abaixo)
docker compose exec -u www-data web ./import-marc.sh -p local/import/import_koha.properties \
     local/harvest/KOHA/<arquivo>.xml

# 4. importar o lote de teste
docker compose exec -u www-data web harvest/batch-import-marc.sh -p local/import/import_koha.properties KOHA
docker compose exec -u www-data web harvest/batch-delete.sh KOHA
```

**Após o teste, apagar `local/harvest/KOHA/last_harvest.txt`.** Uma coleta com `--from` grava a data, e a coleta seguinte seria incremental, sem os registros anteriores a dezembro.

Conferência:

```bash
S="http://localhost:8983/solr/biblio/select"
curl -s "$S?q=id:koha-*&rows=0"                                     # total de documentos do Koha
curl -s "$S?q=id:koha-2008&fl=id,title,author,format,language,publishDate,building,url"
curl -s "$S?q=id:koha-*&rows=0&facet=true&facet.field=format&facet.field=language&facet.field=building&facet.mincount=1"
```

E na interface: `http://localhost:8090/vufind/Record/koha-2008`, aba "Visão da equipe" (MARC completo).

Para remover **só** o Koha do índice (repetir o teste do zero), sem afetar o RIDI:

```bash
curl 'http://localhost:8983/solr/biblio/update?commit=true' -H 'Content-Type: application/json' \
     -d '{"delete":{"query":"id:koha-*"}}'
```

A sintaxe de `id = 999c, first, (pattern_map.koha_id)` (combinação de `first` com `pattern_map`) segue o padrão do `import/marc.properties` (`oclc_num = 035a, (pattern_map.oclc_num)`), mas deve ser **confirmada no passo 3**: se o `id` sair sem o prefixo, os `.delete` não vão casar.

Checklist do teste:

- [ ] `id` no formato `koha-<biblionumber>`, igual ao nome dos `.delete`
- [ ] `format` com os nomes do mapa, sem "Materiais mistos"/"Manuscrito" vindos do leader
- [ ] `language` sem `r d`, `g d`
- [ ] `publishDate` preenchido para datas como `[1990?]`
- [ ] faceta "Número de chamada" sem valores estranhos (CDU tratada como LC)
- [ ] registro analítico (com `773`) exibe "Publicado em"
- [ ] links do `856` aparecem e abrem
- [ ] busca por um termo do RIDI e do Koha traz as duas fontes, e a faceta "Biblioteca" separa as duas

## 2.5 Coleta e importação completas

```bash
# remover stopAfter do [KOHA] e apagar last_harvest.txt do teste
rm -f local/harvest/KOHA/last_harvest.txt
docker compose exec -u www-data web php harvest/harvest_oai.php KOHA
docker compose exec -u www-data web harvest/batch-import-marc.sh -p local/import/import_koha.properties KOHA
docker compose exec -u www-data web harvest/batch-delete.sh KOHA
```

Estimativas: ~362 páginas, ~10 min de coleta, ~75 MB, 14.609 registros + 3.441 `.delete`. O `batch-import-marc.sh` envia 10 arquivos por chamada ao SolrMarc (opção `-x` para aumentar), o que deve ser bem mais rápido que o `import-xsl.php` do RIDI (um processo PHP por arquivo).

Se a coleta parar com **HTTP 403**, ver [01 §1.8](01-analise-da-fonte.md#18-comportamento-do-servidor): a última página registrada em `last_state.txt` indica onde parou, e o caso deve ir para a equipe do Koha.

## 2.6 Validação sobre a coleção completa

Lição do RIDI: três defeitos de normalização (ORCID como pessoa, coorientador como orientador, idioma `fra`) **só apareceram com a coleção inteira** ([../ridi/08 §8.5](../ridi/08-migracao-xoai.md#85-validação-paridade-com-o-dim)). Depois da importação completa:

1. Facetas `format`, `language`, `publishDate`, `topic_facet`, `callnumber-first` com `facet.limit=-1`: procurar valores inválidos.
2. Contagem de documentos sem `title`, sem `author` e sem `publishDate`.
3. Lista de valores de `942 $c` encontrados **fora** do mapa (aparecem crus na faceta).
4. Comparar o total no Solr (`id:koha-*`) com os 14.609 ativos.

## 2.7 Agendamento

Junto com o RIDI, no modelo de [../execution.md §5](../execution.md):

```bash
php harvest/harvest_oai.php                    # todas as fontes do oai.ini (RIDI e KOHA)
harvest/batch-import-xsl.sh RIDI ridi-xoai.properties
harvest/batch-import-marc.sh -p local/import/import_koha.properties KOHA
harvest/batch-delete.sh RIDI
harvest/batch-delete.sh KOHA
```

Como o Koha declara `deletedRecord = persistent`, a coleta incremental basta. Uma recoleta completa só é necessária após mudanças na configuração de importação.
