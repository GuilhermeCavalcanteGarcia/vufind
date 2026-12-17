# 3. Coleta (harvest)

## 3.1 Configuração: `local/harvest/oai.ini`

O arquivo em `local/harvest/` tem precedência sobre `harvest/oai.ini` (que vem do VuFind com tudo comentado), mantendo o núcleo intacto.

```ini
[RIDI]
url             = https://ridi.ibict.br/server/oai/request
metadataPrefix  = xoai
idSearch[]      = "/^oai:ridi.ibict.br:/"
idReplace[]     = "ridi-"
idSearch[]      = "/\//"
idReplace[]     = "-"
injectId        = "identifier"
injectDate      = "datestamp"
injectSetSpec   = "setSpec"
injectSetName   = "setName"
dateGranularity = auto
harvestedIdLog  = harvest.log
sanitize        = true
timeout         = 180
```

Até 11/12/2026 a seção usava `metadataPrefix = dim`, `timeout = 120` e `stopAfter = 30` (coleta de teste). Ver [08-migracao-xoai.md](08-migracao-xoai.md).

| Parâmetro | Por quê |
| --- | --- |
| `[RIDI]` | Nome da fonte: argumento do `harvest_oai.php` e nome da pasta `local/harvest/RIDI/` |
| `metadataPrefix = xoai` | Metadados qualificados completos + arquivos e políticas de acesso (ver [02](02-analise-da-fonte.md#decisão-xoai-desde-14122026-antes-dim) e [08](08-migracao-xoai.md)) |
| `idSearch` / `idReplace` (2 pares) | Normaliza o identificador: `oai:ridi.ibict.br:123456789/147` → `ridi-123456789-147`. O prefixo `ridi-` evita colisão com outras fontes no mesmo índice (Koha, OJS…); a troca de `/` por `-` torna o ID seguro para URL (`/Record/<id>`) e nome de arquivo. **Os arrays são pareados**: 1º search com 1º replace, etc. |
| `injectId` | Copia o ID já tratado para dentro do metadado (`<identifier>`), onde o XSLT o lê para o campo `id` do Solr. No `xoai`, os elementos injetados herdam o namespace padrão da raiz e o XSLT os lê por `local-name()` |
| `injectDate` | Copia o `datestamp` (`<datestamp>`). O XSLT o usa no *change tracking*: o VuFind compara o `datestamp` com o da última importação para decidir se atualiza `last_indexed` (`first_indexed` é a data da 1ª indexação no VuFind, não o `datestamp`) |
| `injectSetSpec` / `injectSetName` | Copia os sets e **seus nomes legíveis** (o harvester consulta `ListSets`) para o registro; o XSLT usa os nomes das coleções `col_*` |
| `dateGranularity = auto` | Lê a granularidade do `Identify` (segundos) para a coleta incremental |
| `harvestedIdLog` | Gera `harvest.log` com os IDs coletados (auditoria) |
| `sanitize = true` | Remove caracteres inválidos em XML que alguns repositórios emitem e que interrompem a coleta |
| `timeout = 180` | Páginas do DSpace podem demorar; o padrão (60 s) é curto para formatos maiores, e a página `xoai` tem ~1,4 MB |
| ~~`stopAfter = 30`~~ | Usado só na coleta de teste (11/12/2026). O limite é verificado ao fim de cada página, por isso foram gravados 100 registros. Removido para a coleta completa |

## 3.2 Execução

```bash
docker compose exec -u www-data web php harvest/harvest_oai.php RIDI
```

Saída da coleta completa em `xoai` (14/12/2026, 12 segundos):

```
Loading set list... found 21
[0 records harvested] Processing 100 records...
[100 records harvested] Processing 100 records...
...
[1200 records harvested] Processing 63 records...
Completed without errors -- 1 source(s) processed.
```

Resultado: 1.252 arquivos `.xml` + 11 `.delete` (= 1.263), 21 MB, e `last_harvest.txt` gravado.

Saída da execução de teste em `dim` (11/12/2026), com `stopAfter = 30`:

```
[0 records harvested] Processing 100 records...
reached limit of records to harvest: 30
stop harvesting.
stopAfter option set; all sources may not have been fully harvested.
Completed without errors -- 1 source(s) processed.
```

## 3.3 O que é gerado

```
local/harvest/RIDI/
├── 1797256007_ridi_123456789_1022.xml   ← um arquivo por registro (prefixo = timestamp da coleta)
├── 1797256007_ridi_123456789_413.delete ← registro excluído na origem (contém só o ID)
├── harvest.log                          ← IDs coletados
├── last_harvest.txt                     ← data da última coleta (criado só quando a coleta termina sem stopAfter)
└── processed/                           ← para onde o batch-import move os XML importados
```

Conteúdo de um arquivo coletado (início): o elemento raiz é o `<metadata>` do `xoai`, com os elementos injetados antes dos campos:

```xml
<metadata xmlns="http://www.lyncode.com/xoai" ...>
  <identifier>ridi-123456789-1022</identifier>
  <datestamp>2026-05-20T13:29:43Z</datestamp>
  <setSpec>com_123456789_507</setSpec>
  <setName>PPGCI IBICT-UFRJ</setName>
  <setSpec>col_123456789_508</setSpec>
  <setName>Teses e Dissertações do PPGCI IBICT-UFRJ</setName>
  <element name="dc">
    <element name="creator">
      <element name="none">
        <field name="value">Gonçalves, Jéssica dos Santos</field>
  ...
```

A estrutura completa do `xoai` (metadados, `bundles`, `others`) está em [08 §8.3](08-migracao-xoai.md#83-estrutura-do-xoai-e-como-o-xslt-a-lê).

## 3.4 Coleta incremental e recoleta

- Após uma coleta completa, o harvester grava `last_harvest.txt`; as execuções seguintes pedem apenas o que mudou desde essa data (`from=`).
- Uma coleta interrompida grava `last_state.txt` (o `resumptionToken`) e retoma de onde parou. Se o token expirar, o harvester remove o arquivo e pede para reiniciar.
- **Recoleta completa**: apagar `local/harvest/RIDI/last_harvest.txt`. Recomendada periodicamente porque o RIDI declara `deletedRecord = transient` (exclusões podem não ser informadas em coletas incrementais).
- A coleta completa foi feita em 14/12/2026, já sem `stopAfter`. A próxima execução de `harvest_oai.php RIDI` será **incremental**.

## 3.5 Filtros da coleta

O OAI-PMH permite filtrar a coleta de **três formas apenas**: por **formato** (`metadataPrefix`), por **set** (coleção ou comunidade) e por **data de alteração** (`from`/`until`). Qualquer outro critério (tipo de documento, idioma, ano de publicação, autor…) **não existe no protocolo** e precisa ser tratado depois da coleta, no VuFind (§3.5.4).

### 3.5.1 Onde cada filtro é configurado

| Filtro | No `oai.ini` | Na linha de comando | Observação |
| --- | --- | --- | --- |
| Formato | `metadataPrefix = xoai` | `--metadataPrefix=xoai` | Um formato por seção |
| Set | `set[] = col_123456789_508` (repetir a linha para vários) | `--set=col_123456789_508` | Sem `set`, coleta o repositório inteiro |
| Data inicial | **não funciona** | `--from=2026-01-01T00:00:00Z` | Ver aviso abaixo |
| Data final | **não funciona** | `--until=2026-06-30T23:59:59Z` | Ver aviso abaixo |
| Limite de registros (teste) | `stopAfter = 30` | `--stopAfter=30` | Não é filtro de conteúdo |

> **Atenção — `from`/`until` só pela linha de comando.** No VuFind 11.1, `HarvesterCommand::harvestSingleRepository()` (`vendor/vufind-org/vufindharvest/src/OaiPmh/HarvesterCommand.php`) sempre sobrescreve `from` e `until` com as opções `--from`/`--until`. Valores escritos no `oai.ini` são **ignorados silenciosamente**. Sem `--from`, o harvester usa a data gravada em `last_harvest.txt` (coleta incremental); sem esse arquivo, coleta tudo.

Exemplo com data, via linha de comando:

```bash
docker compose exec -u www-data web php harvest/harvest_oai.php RIDI --from=2026-06-01T00:00:00Z
```

O formato da data deve respeitar a granularidade do repositório (`YYYY-MM-DDThh:mm:ssZ` no RIDI; `YYYY-MM-DD` também é aceito pelo protocolo).

### 3.5.2 Filtro por set

Contagem de registros por set no RIDI (consulta `ListIdentifiers` em 11/12/2026, incluindo excluídos):

| Comunidade (`com_`) | Registros |
| --- | ---: |
| `com_123456789_6` IBICT (1976– ) | 794 |
| `com_123456789_507` PPGCI IBICT-UFRJ | 445 |
| `com_123456789_152` IBBD (1954-1975) | 22 |
| `com_123456789_896` PPGCI IBICT-UFF | 2 |
| `com_123456789_1467` PPGCI IBICT | 0 |
| **Total** | **1.263** |

| Coleção (`col_`) | Registros |
| --- | ---: |
| `col_123456789_508` Teses e Dissertações do PPGCI IBICT-UFRJ | 445 |
| `col_123456789_8` Artigos em Revistas publicadas no Brasil | 335 |
| `col_123456789_37` Trabalhos apresentados em Congresso no Brasil | 229 |
| `col_123456789_7` Livros e Capítulos de Livros Nacionais | 142 |
| `col_123456789_38` Trabalhos apresentados em Congresso no Exterior | 38 |
| `col_123456789_32` Artigos em Revistas publicadas no Exterior | 21 |
| `col_123456789_209` Artigos em Revistas publicadas no Brasil (IBBD) | 18 |
| `col_123456789_34` Teses de Doutorado | 18 |
| `col_123456789_19` Dissertações de Mestrado | 11 |
| `col_123456789_153` Dissertações de Mestrado (IBBD) | 2 |
| `col_123456789_897` Teses e Dissertações do PPGCI IBICT-UFF | 2 |
| `col_123456789_415` Artigos em Revistas publicadas no Exterior (IBBD) | 1 |
| `col_123456789_211` Trabalhos apresentados em Congresso no Exterior (IBBD) | 1 |
| `col_123456789_345` Livros e Capítulos de Livros Nacionais (IBBD) | 0 |
| `col_123456789_1465` Relatórios de pesquisa de pós-doutorado | 0 |
| `col_123456789_1469` Teses e Dissertações do PPGCI IBICT | 0 |
| **Total** | **1.263** |

Observações:

- Cada registro pertence a **uma** comunidade e **uma** coleção (as somas fecham em 1.263). Comunidade = coleções dela somadas.
- Quatro sets estão **vazios** (pedir um deles retorna `noRecordsMatch`, sem erro na coleta).
- Com vários `set[]`, o harvester coleta cada set em sequência. Um registro presente em dois sets pedidos seria baixado duas vezes, mas tem o mesmo ID e não duplica no índice.
- Uma **coleção nova** criada no RIDI não entra automaticamente numa configuração com `set[]` fixo; sem `set[]`, entra.
- `stopAfter` é aplicado **por set** (e só ao fim de cada página de 100).

Exemplos:

```ini
; Só teses e dissertações (todas as coleções desse tipo)
set[] = col_123456789_508   ; PPGCI IBICT-UFRJ
set[] = col_123456789_897   ; PPGCI IBICT-UFF
set[] = col_123456789_34    ; Teses de Doutorado
set[] = col_123456789_19    ; Dissertações de Mestrado
set[] = col_123456789_153   ; Dissertações de Mestrado (IBBD)

; Só o acervo histórico do IBBD
set[] = com_123456789_152
```

### 3.5.3 Filtro por data

A data usada pelo OAI-PMH é o **`datestamp`: data da última alteração do registro no repositório**, e **não** a data de publicação (`dc.date.issued`).

| Consulta (`ListIdentifiers`, 11/12/2026) | Registros |
| --- | ---: |
| sem data | 1.263 |
| `from=2026-01-01T00:00:00Z` | 1.231 |
| `from=2026-06-01T00:00:00Z` | 35 |
| `from=2026-12-01T00:00:00Z` | 0 (`noRecordsMatch`) |

Ou seja, **97% dos registros foram alterados em 2026**, embora tenham sido publicados entre 1972 e 2026 (provavelmente por migração ou reprocessamento do DSpace). Portanto `from` serve para **coleta incremental** (pegar só o que mudou), mas **não** para selecionar documentos por época de publicação.

### 3.5.4 Filtros por conteúdo (fora do protocolo)

Para critérios que o OAI-PMH não oferece:

| Estratégia | Como | Quando usar |
| --- | --- | --- |
| 1. Set equivalente | Escolher os sets que correspondem ao recorte (ex.: coleções de teses = filtro por tipo) | **Primeira opção**: o filtro acontece na origem, nada desnecessário é baixado |
| 2. Filtrar na importação | Coletar tudo e fazer o `ridi-xoai.xsl` não gerar documento para registros fora do critério (`dc.type`, `dc.language`, `dc.date.issued`…) | Recorte permanente que não corresponde a sets |
| 3. Remover do índice | Após importar, `delete` por consulta no Solr (ex.: `{"delete":{"query":"building:RIDI AND format:Apresentação"}}`) | Correções pontuais; precisa ser repetido a cada importação |
| 4. Esconder na interface | Filtro fixo em `local/config/vufind/searches.ini`: seção `[HiddenFilters]` (ex.: `format = "Tese"`) ou `[RawHiddenFilters]` para consultas booleanas (ex.: `0 = "format:\"Tese\" OR format:\"Dissertação\""`). O filtro é aplicado a toda busca sem aparecer para o usuário | Os dados ficam no índice e podem ser reexibidos sem nova coleta; **mais fácil de desfazer** |

Recomendação: definir primeiro **o recorte desejado** com a equipe; se ele coincidir com sets, usar a estratégia 1; caso contrário, a 4 enquanto o recorte ainda está em discussão, e a 2 quando estiver definido.

### 3.5.5 Testar um filtro antes de coletar

Use `ListIdentifiers` (só cabeçalhos, rápido) com os mesmos parâmetros e veja `completeListSize` (ou conte os `<header>` quando houver uma única página):

```bash
curl -s "https://ridi.ibict.br/server/oai/request?verb=ListIdentifiers&metadataPrefix=xoai&set=col_123456789_34" \
  | grep -o '<header' | wc -l
```

Mais exemplos de consultas manuais em [06-requisicoes-manuais.md](06-requisicoes-manuais.md).
