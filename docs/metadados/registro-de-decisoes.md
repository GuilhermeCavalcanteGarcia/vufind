# Registro de decisões de metadados: integrações RIDI e Koha → VuFind

> **Para:** equipe interna do Ibict (bibliotecários e equipe técnica).
> **Situação:** todas as decisões estão com status **Proposto** e aguardam parecer. Nenhuma regra de conversão deve ser criada ou alterada sem aprovação registrada aqui.
> **Data de referência dos números:** 14/12/2026. RIDI: os 1.252 registros coletados e indexados. Koha: varredura completa dos cabeçalhos (14.609 registros ativos) e amostra aleatória de 150 registros completos.

## Como usar este documento

Cada linha das tabelas da seção 2 é **uma decisão**. Para cada uma, a equipe preenche a coluna **Parecer da equipe** com uma das opções:

- **Aprovado:** a regra atual fica como está.
- **Alterar:** indicar qual alternativa (ou outra regra).
- **Rejeitado:** a regra deve ser removida.

A coluna **Origem da decisão** diz de onde veio a regra:

| Origem | Significado |
| --- | --- |
| herdada do ridi-dim.xsl (11/12) | Regra criada na primeira integração do RIDI (formato `dim`) e mantida na migração |
| tomada pelo Claude na migração xoai (14/12) | Regra **nova**, introduzida na migração para o formato `xoai` sem consulta à equipe |
| correção técnica de erro | Conserto de um defeito (o resultado anterior estava objetivamente errado), mas o comportamento corrigido também precisa de aprovação |
| proposta pelo Claude no plano do Koha (14/12) | Só para o Koha: nada foi implementado; a regra está escrita em [../koha/02-plano-de-implementacao.md](../koha/02-plano-de-implementacao.md) |
| padrão do VuFind | Só para o Koha: comportamento padrão do importador MARC do VuFind (`import/marc.properties`), que valeria se nada fosse configurado |

Para o RIDI, a coluna **Regra aplicada hoje** descreve o que está no índice local. Para o Koha, a regra é sempre "não implementado" mais a proposta.

Os números do Koha marcados com "≈" são **estimativas**: proporção na amostra de 150 × 14.609 registros ativos.

---

## 1. Padrões envolvidos

### 1.1 Origem: Dublin Core qualificado do DSpace (RIDI)

O RIDI usa o DSpace 7, que descreve os documentos em **Dublin Core qualificado**. Cada dado é identificado por três partes: `esquema.elemento.qualificador`.

- `dc.title`: título (sem qualificador).
- `dc.title.alternative`: título em outro idioma (qualificador `alternative`).
- `dc.date.issued`: data de publicação.

O RIDI segue o **padrão de teses e dissertações** usado em repositórios brasileiros (o mesmo da BDTD), que acrescenta qualificadores locais ao elemento `contributor` (contribuidor) e ao `creator` (autor):

| Qualificador | Significado | Exemplo real |
| --- | --- | --- |
| `dc.contributor.advisor1`, `advisor2` (ou `advisor` sem número) | Orientador(es) | `ridi-123456789-1022`: "Souza, Rosali Fernandez de" |
| `dc.contributor.advisor-co1`, `advisor-co2` | Coorientador(es) | `ridi-123456789-1162`: "Soares, Maria Luisa Ramos de Oliveira" |
| `dc.contributor.referee1` … `referee5` | Membros da banca | `ridi-123456789-1022`: "Sales, Rodrigo de" |
| `…Lattes` (ex.: `dc.creator.Lattes`, `advisor1Lattes`) | Endereço do currículo Lattes da pessoa | "http://lattes.cnpq.br/0626741825661121" |
| `…ID` (ex.: `dc.creator.ID`, `advisor1ID`, `referee1ID`) | ORCID da pessoa | `ridi-123456789-1488`: "https://orcid.org/0000-0003-3426-5958" |

O número no fim do qualificador indica a **ordem** (1º orientador, 2º membro da banca…). `advisor1Lattes` é o Lattes de quem está em `advisor1`.

O DSpace publica esses dados por OAI-PMH em vários formatos. Desde 14/12/2026 a coleta usa o **`xoai`**, que traz todos os campos acima e também a lista de **arquivos** do item (PDFs, miniatura) com suas permissões de acesso. Antes usava o **`dim`**, que tem os mesmos campos, mas sem os arquivos.

### 1.2 Origem: MARC21 (Koha)

O Koha descreve o acervo em **MARC21 bibliográfico**, o formato de catalogação usado em bibliotecas. Cada dado está num **campo** de três dígitos e num **subcampo** de uma letra:

| Campo | Conteúdo | Exemplo real (amostra do Koha) |
| --- | --- | --- |
| Leader | Cabeçalho codificado; a posição 06 indica o tipo de material | `01254npm a2200265uu 4500` (`p` = material misto) |
| `008` | Dados codificados de tamanho fixo; posições 35–37 = idioma | `…|0|| 0 eng d` |
| `100 $a` | Autor pessoal principal | biblionumber 1278: "Neves, Jorge Tadeu de Ramos" |
| `111 $a` | Evento como autor | 1014: "Workshop on the Teaching of Classification" |
| `245 $a $b` | Título e subtítulo | 1: "E-LIS : The open archive for Library and Information Science" |
| `264 $a $b $c` | Local, editora e data de publicação | 1014: "New York : Columbia University, 1968" |
| `650 $a` | Assunto tópico | 1: "Ciência da informação" |
| `773` | Documento-fonte (o item faz parte de outro, ex.: trabalho em anais) | 1278: "Encontro Nacional de Pesquisa em Ciencia da Informacao, 5 … Anais" |
| `856 $u` | Link eletrônico | 1: "http://eprints.rclis.org/" |
| `942 $c` | **Tipo de item do Koha** (campo local do Koha, não padrão MARC) | `7` = Livro, `4` = Evento |
| `952` | **Exemplares** (campo local do Koha) | Não vem no OAI-PMH do Ibict |
| `999 $c` | Número do registro no Koha (*biblionumber*) | `2008` |

O catálogo do Ibict foi migrado do PHL para o Koha (todos os registros têm `999 $b PHL2MARC21 1.1`), o que explica alguns problemas descritos na seção 4.

### 1.3 Destino: esquema Solr do VuFind

O VuFind não guarda os registros no formato de origem: ele indexa um documento com **campos fixos**, definidos em `solr/vufind/biblio/conf/schema.xml`. Toda integração é uma **conversão** dos campos de origem para esses campos de destino. Os principais:

| Campo VuFind | Uso na interface | Aceita vários valores? |
| --- | --- | --- |
| `id` | Endereço do registro (`/Record/<id>`) | Não |
| `title`, `title_sort`, `title_alt` | Título exibido, ordenação, títulos alternativos | `title_alt` sim |
| `author` / `author2` + `author2_role` | Autoria principal / demais pessoas com seu **papel** | Sim |
| `topic`, `topic_facet` | Assunto (busca e filtro) | Sim |
| `publishDate` | Ano de publicação (filtro de intervalo e ordenação) | Sim |
| `language` | Idioma (filtro) | Sim |
| `format` | Tipo de documento (filtro "Formato") | Sim |
| `description` | Resumo | **Não** (só um valor) |
| `publisher` | Editora | Sim |
| `institution`, `building`, `collection` | Instituição, fonte ("Biblioteca") e coleção (filtros) | Sim |
| `url` | Links exibidos no registro | Sim |
| `thumbnail` | Imagem de capa | Não |
| `allfields` | Texto pesquisável pela busca geral, sem exibição | Sim |

Um dado de origem **sem campo de destino** não aparece na tela nem nos filtros, mas pode continuar **pesquisável** se for para `allfields`.

### 1.4 Papéis de autoria: lista de relatores MARC

O VuFind exibe o papel de cada pessoa a partir de um **código de relator** da lista MARC (*MARC Code List for Relators*, Library of Congress), traduzido em `languages/CreatorRoles/pt-br.ini`:

| Código | Termo MARC | Rótulo padrão do VuFind em pt-br | Uso no RIDI |
| --- | --- | --- | --- |
| `ths` | *Thesis advisor* | "Orientador" | Orientadores |
| `dgc` | *Degree committee member* | "Membro da comissão de título" | Membros da banca |
| — | (não existe código para coorientador) | — | Ver RIDI-09 |

No Koha (MARC), o papel vem do subcampo `$e` ou `$4` dos campos `100`/`700`, quando o catalogador o preenche.

### 1.5 Idioma: ISO 639-2

O VuFind traduz os idiomas a partir de códigos **ISO 639-2** de três letras (`import/translation_maps/language_map.properties`: `por` → Portuguese → "Português" na interface). A norma tem duas variantes para alguns idiomas:

| Idioma | 639-2/**B** (bibliográfico, usado pelo MARC e pelo VuFind) | 639-2/**T** (terminológico) |
| --- | --- | --- |
| Francês | `fre` | `fra` |
| Alemão | `ger` | `deu` |

O RIDI usa códigos (`por`, `eng`, `fra`) misturados com **texto livre** ("Português", "Inglês"). O Koha usa o código do `008` (posições 35–37), que segue o 639-2/B.

### 1.6 Tipo de documento: sem vocabulário controlado

Não existe hoje um **vocabulário controlado único** para o tipo de documento:

- **RIDI** (`dc.type`): valores livres ("Artigo", "Artigo de Periódico", "Trabalho apresentado em evento", "Dissertação", "Tese"…). Não segue o vocabulário COAR nem o da BDTD.
- **Koha** (`942 $c`): códigos locais (`4`, `7`, `FOL`…) com nomes definidos na administração do Koha.
- **VuFind**: o filtro "Formato" mostra o texto que for indexado, sem validação.

Por isso a faceta "Formato" só será coerente entre as duas fontes se a equipe definir **um vocabulário único** (pergunta P1, seção 3).

---

## 2. Decisões por tema

Colunas: **ID** · **Campo de origem (exemplo real)** · **Destino no VuFind** · **Regra aplicada hoje** · **Origem da decisão** · **Alternativas** · **Pergunta para a equipe** · **Impacto** · **Status** · **Parecer da equipe**.

### 2.1 Identificação da fonte

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-01 | Identificador OAI `oai:ridi.ibict.br:123456789/147` | `id` | `ridi-123456789-147` (prefixo `ridi-`, `/` trocado por `-`) | herdada do ridi-dim.xsl (11/12) | Usar só o handle (`123456789-147`); outro prefixo | O formato `ridi-<handle>` é aceito como identificador permanente do registro no VuFind? | 1.252 registros; mudar depois quebra links salvos | Proposto | |
| RIDI-02 | — (valor fixo) | `institution`, `building` | `institution = Ibict`, `building = RIDI` | herdada do ridi-dim.xsl (11/12) | `building = "Repositório Institucional do Ibict"` ou "RIDI – Repositório…" | Qual nome deve aparecer no filtro "Biblioteca" para identificar o RIDI? | 1.252 registros | Proposto | |
| RIDI-03 | Set OAI `col_123456789_508` + nome "Teses e Dissertações do PPGCI IBICT-UFRJ" | `collection` | Nome da **coleção** DSpace; comunidades (`com_*`) descartadas | herdada do ridi-dim.xsl (11/12) | Indexar também a comunidade; não indexar | A coleção DSpace deve ser usada como "Coleção" no VuFind? E as comunidades (IBICT, IBBD, PPGCI)? | 1.252 registros, 13 coleções com registros. O filtro ainda não aparece na interface | Proposto | |
| RIDI-04 | — | `record_format` | `dspace`: exibição pelo modelo genérico do VuFind (`SolrDefault`) | herdada do ridi-dim.xsl (11/12) | Exibição própria (template ou driver dedicado) | A exibição genérica atende, ou o registro do RIDI precisa de uma página com campos próprios (programa, banca, Lattes)? | 1.252 registros | Proposto | |
| KOHA-01 | Identificador OAI `oai:biblioteca.ibict.br:2008`; `999 $c` = `2008`; `001` = `610241136203` (número do PHL) | `id` | Não implementado. Proposta: `koha-<999 $c>` (`koha-2008`) | proposta pelo Claude no plano do Koha (14/12) | `001` (padrão do VuFind) | O identificador do Koha no VuFind deve ser o *biblionumber* com prefixo `koha-`? | 14.609 registros | Proposto | |
| KOHA-02 | — (valor fixo) | `institution`, `building`, `collection` | Não implementado. Proposta: `Ibict` / `Biblioteca do Ibict` / `Catálogo da Biblioteca` | proposta pelo Claude no plano do Koha (14/12) | `building = "Biblioteca do IBICT"` (nome do `Identify`); usar a biblioteca do exemplar (952), se vier | Quais nomes de instituição, biblioteca e coleção devem identificar o Koha? | 14.609 registros | Proposto | |
| KOHA-03 | Registro MARCXML | `record_format`, exibição | Não implementado. Proposta: `marc`, exibição pelo modelo MARC do VuFind (registro completo, aba "Visão da equipe") | proposta pelo Claude no plano do Koha (14/12) | Converter por XSLT com exibição genérica, como o RIDI | A exibição MARC completa do VuFind é desejada para o Koha? | 14.609 registros | Proposto | |

### 2.2 Título

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-05 | `dc.title` — `ridi-123456789-1022`: "Geociências como área do conhecimento no Brasil" | `title`, `title_short`, `title_full`, `title_sort` | 1º valor, espaços extras removidos; ordenação sem artigo inicial, minúsculas e sem acento | herdada do ridi-dim.xsl (11/12) | Separar subtítulo (após ":") em `title_sub` | Separar título e subtítulo é necessário? | 1.252 registros | Proposto | |
| RIDI-06 | `dc.title.alternative` — `ridi-123456789-1025`: "Melhoramento dos metadados da LA Referencia pela vinculação…" | `title_alt` | Todos os valores | herdada do ridi-dim.xsl (11/12) | Não indexar | Títulos em outro idioma devem ser pesquisáveis e exibidos como "Outros títulos"? | 259 registros | Proposto | |
| KOHA-04 | `245 $a $b` — biblionumber 1: "E-LIS : The open archive for Library and Information Science" | `title`, `title_sub`, `title_sort` | Não implementado. Padrão do VuFind: título = `245 $a $b`; sem `245 $c` no acervo | padrão do VuFind | Incluir `245 $n $p` (partes) | O padrão do VuFind para título atende? | 14.609 registros (`245 $c` ausente em 150 de 150 na amostra) | Proposto | |

### 2.3 Autoria e papéis

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-07 | `dc.creator` — `ridi-123456789-1022`: "Gonçalves, Jéssica dos Santos" | `author` (+ `author_sort` com o 1º) | Todos os valores de `dc.creator` sem qualificador e de `dc.contributor.author` | herdada do ridi-dim.xsl (11/12) | — | Aprovado tratar `dc.creator` como autoria principal? | 1.252 registros (o conversor padrão do VuFind deixava os 1.252 sem autor) | Proposto | |
| RIDI-08 | `dc.contributor.advisor1` — `ridi-123456789-1022`: "Souza, Rosali Fernandez de" | `author2` + papel `ths` → "Orientador" | Qualificador `advisor` ou `advisorN` | herdada do ridi-dim.xsl (11/12); regra de seleção alterada por correção técnica de erro (14/12, ver RIDI-12) | — | Aprovado exibir orientadores como "Orientador"? | 473 registros | Proposto | |
| RIDI-09 | `dc.contributor.advisor-co1` — `ridi-123456789-1162`: "Soares, Maria Luisa Ramos de Oliveira" | `author2` + papel **`ths-co`** → "Coorientador" | Código local `ths-co` (não existe na lista MARC), rótulo em `local/languages/CreatorRoles/pt-br.ini` | tomada pelo Claude na migração xoai (14/12) | (a) `ths` ("Orientador", como antes de 14/12); (b) código MARC genérico `ctb` ("Contribuinte"); (c) não exibir | Coorientadores devem aparecer como "Coorientador" (código local), como "Orientador" ou de outra forma? | 120 registros (121 nomes). Antes de 14/12, apareciam como "Orientador" | Proposto | |
| RIDI-10 | `dc.contributor.referee1` — `ridi-123456789-1022`: "Sales, Rodrigo de" | `author2` + papel `dgc` | Qualificador `refereeN` | herdada do ridi-dim.xsl (11/12) | Código `ctb`; não exibir | Aprovado registrar a banca com o código MARC `dgc`? | 451 registros | Proposto | |
| RIDI-11 | (rótulo do papel `dgc`) | Texto na interface | **"Membro da banca"**, sobrescrevendo o padrão "Membro da comissão de título" em `local/languages/CreatorRoles/pt-br.ini` | tomada pelo Claude na migração xoai (14/12) | Manter o padrão do VuFind; "Banca examinadora" | Qual rótulo usar para membros de banca? | 451 registros; afeta também qualquer outra fonte que use `dgc` | Proposto | |
| RIDI-12 | `dc.contributor.advisor1ID`, `referee2ID` — `ridi-123456789-1419`: "https://orcid.org/0000-0002-0082-2392" | Nenhum (só `allfields`) | Só entram como pessoa os qualificadores que, sem os dígitos, são exatamente `advisor`, `advisor-co` ou `referee`. Os ORCID e Lattes ficam de fora | correção técnica de erro | Exibir o ORCID como link junto ao nome (exige desenvolvimento) | Aprovada a correção? Os ORCID devem ser aproveitados de outra forma (ver RIDI-37)? | 2 registros exibiam endereços ORCID como se fossem nomes de orientador e de banca | Proposto | |
| RIDI-13 | `dc.contributor.editor` — `ridi-123456789-400`: "Unicamp : Labjor : OEI : OECID : FECYT" | `author_corporate` | Todos os valores | herdada do ridi-dim.xsl (11/12) (veio do conversor padrão do VuFind) | `author2` com papel `edt` ("Editor") | Editores devem aparecer como autoria institucional ou como "Editor"? | 1 registro | Proposto | |
| KOHA-05 | `100 $a` — 1278: "Neves, Jorge Tadeu de Ramos"; `111 $a` — 1014: "Workshop on the Teaching of Classification"; `700 $a` — 1278: "Ferreira, Marta Araújo Tavares." | `author`, `author2`, `author_corporate` + papéis | Não implementado. Padrão do VuFind: `100`/`700` pessoais, `110`/`111`/`710`/`711` institucionais e eventos; papel de `$e`/`$4` | padrão do VuFind | — | O padrão do VuFind para autoria MARC atende? | `100` em 88 de 150 (≈8.600); `111` em 42 de 150 (≈4.100); `700` em 35 de 150 (≈3.400) | Proposto | |

### 2.4 Assuntos

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-14 | `dc.subject` — `ridi-123456789-1022`: "Ciência da informação" (2 vezes), "Organização do conhecimento", "Knowledge organization"… | `topic`, `topic_facet` | `dc.subject`, `dc.subject.alternative` e `dcterms.subject`; **repetições idênticas dentro do mesmo registro removidas** | herdada do ridi-dim.xsl (11/12) | Manter repetições | Aprovado remover repetições exatas dentro do registro? | 1.243 registros com assunto | Proposto | |
| RIDI-15 | `dc.subject.cnpq` — `ridi-123456789-1022`: "Ciência da informação" | Nenhum (só `allfields`) | Área CNPq **não** entra no assunto | herdada do ridi-dim.xsl (11/12) | (a) Filtro próprio "Área do conhecimento (CNPq)"; (b) misturar com assuntos | A área CNPq deve virar um filtro próprio? | 733 registros (+ `dc.knowledgearea.cnpq` em 34) | Proposto | |
| RIDI-16 | `dc.subject` em pt e en no mesmo registro: "Ciência da Informação" e "Information Science" | `topic_facet` | Os dois idiomas no mesmo filtro | herdada do ridi-dim.xsl (11/12) | Separar por idioma (não é possível automaticamente: todos vêm marcados como `pt_BR`) | Aceitável ter termos em inglês no filtro "Assunto"? | "Information Science" sozinho aparece em 176 registros | Proposto | |
| RIDI-17 | `dc.subject` com grafias variantes: "Ciência da Informação" (271), "Ciência da informação" (58), "ciência da Informação" (2), "Ciencia da informação" (1) | `topic_facet` | **Nenhuma normalização**: cada grafia é um valor do filtro | herdada do ridi-dim.xsl (11/12) | (a) Corrigir no RIDI (ver seção 4); (b) padronizar caixa no VuFind; (c) aceitar | Como tratar as variações de caixa e acento? | 297 grupos de termos com variação; 631 valores; 2.340 ocorrências | Proposto | |
| KOHA-06 | `650 $a` — biblionumber 1: "Ciência da informação" (`$9 30` = autoridade do Koha) | `topic`, `topic_facet` | Não implementado. Padrão do VuFind: `600`, `610`, `611`, `630`, `650`, `653`, `656`, só subcampos alfabéticos | padrão do VuFind | Incluir `651` (geográfico) no assunto | O padrão atende? Assuntos geográficos (`651`, ex.: "Brasil") devem ir para o filtro "Região"? | `650` em 149 de 150 (507 ocorrências); `651` em 16 de 150 | Proposto | |

### 2.5 Data

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-18 | `dc.date.issued` — `ridi-123456789-1022`: "2018-04-16" | `publishDate`, `publishDateSort` | Só o **ano** (4 primeiros caracteres) | herdada do ridi-dim.xsl (11/12) | Exibir a data completa no registro | Basta o ano? | Formatos na origem: `AAAA` (644), `AAAA-MM-DD` (570), `AAAA-MM` (37); 1 registro sem data (`ridi-123456789-21`) | Proposto | |
| RIDI-19 | `dc.date.accessioned` / `available` — "2012-01-02T16:44:28Z" | Nenhum (só `allfields`) | Datas administrativas do DSpace não exibidas | herdada do ridi-dim.xsl (11/12) | Usar como "data de depósito" | Interessa exibir a data de depósito no RIDI? | 1.250 registros | Proposto | |
| KOHA-07 | `264 $c` — 1014: "1968"; outras formas: "[1990?]", "c1985", "[19--?]" | `publishDate` | Não implementado. Padrão do VuFind (lê `260` e `264`) | padrão do VuFind | — | O padrão atende para datas incertas como "[19--?]"? | `264` em 149 de 150; pelo menos 11 de 150 com data entre colchetes, com "?" ou com "c" | Proposto | |

### 2.6 Idioma

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-20 | `dc.language` / `dc.language.iso` — "por", "Português", "Inglês", "eng" | `language` | Texto livre convertido para código (`ridi_language_map.properties`: "Português" → `por`) e depois para o nome (`language_map` do VuFind) | herdada do ridi-dim.xsl (11/12) | Corrigir só na origem | Aprovado converter o texto livre? | `dc.language` em 769 e `.iso` em 483 registros; texto livre: "Português" (30), "Inglês" (4) | Proposto | |
| RIDI-21 | `dc.language` — "fra" | `language` | `fra` → `fre` (e `deu` → `ger`), para o VuFind reconhecer | tomada pelo Claude na migração xoai (14/12) | Corrigir na origem para `fre` | Aprovado converter 639-2/T em 639-2/B? | 4 registros (exibiam "fra" sem tradução); `deu` não ocorre hoje | Proposto | |
| KOHA-08 | `008/35-37` — "eng", "por"; registro 103 com `008` deslocado: `0000s1982    xx ||||gr    |0|| 0 eng d` | `language` | Não implementado. Proposta: `008/35-37` + `041 $a`; códigos inválidos (`r d`, `g d`) descartados | proposta pelo Claude no plano do Koha (14/12) | Corrigir o `008` na origem antes de integrar | Aceitável indexar sem idioma os registros com `008` defeituoso até a correção? | ≈2.700 registros com `008` fora do padrão (28 de 150) | Proposto | |

### 2.7 Tipo de documento

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-22 | `dc.type` — "Artigo de Periódico" | `format` | "Artigo de Periódico", "Artigo de periódico", "artigo" → **"Artigo"** (`ridi_type_map.properties`) | herdada do ridi-dim.xsl (11/12) | Manter separados | Aprovada a unificação em "Artigo"? Depende do vocabulário único (P1) | 101 registros ("Artigo" passa de 281 para 382) | Proposto | |
| RIDI-23 | `dc.type` — "Trabalho apresentado em evento" | `format` | → **"Trabalho em evento"** | herdada do ridi-dim.xsl (11/12) | Manter o texto original | Qual termo usar? Depende de P1 | 228 registros | Proposto | |
| RIDI-24 | `dc.type` — "Dissertação", "Tese", "Livro", "Capítulo de livro", "Apresentação", "Outro" | `format` | Sem alteração (correções de grafia previstas no mapa: "Capitulo de livro", "dissertação", "tese", hoje sem ocorrências) | herdada do ridi-dim.xsl (11/12) | — | Os demais termos ficam como estão? Depende de P1 | 262 / 211 / 103 / 33 / 28 / 1 registros; 4 registros sem `dc.type` | Proposto | |
| KOHA-09 | `942 $c` — `7` (Livro), `4` (Evento), `FOL` (Folheto), `95` (Obra de referência); leader/06 `p` ou `t` | `format` | Não implementado. Proposta: mapa `942 $c` → nome (28 códigos), com renomeações: `4` "Evento" → **"Anais de evento"**, "Video" → "Vídeo", "Doc. Eletrônico" → "Documento eletrônico", "Internet" → "Recurso da internet" | proposta pelo Claude no plano do Koha (14/12) | (a) Nomes exatamente como no Koha; (b) vocabulário único com o RIDI (P1); (c) padrão do VuFind pelo leader (resultaria em "Materiais mistos"/"Manuscrito") | Qual vocabulário usar? As renomeações estão aprovadas? | 14.609 registros. Amostra: Livro 72, Evento 71, Catálogo 4, outros 3 (de 150) | Proposto | |

### 2.8 Resumo

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-25 | `dc.description.resumo` (pt) e `dc.description.abstract` (en) — `ridi-123456789-1022`: "A organização do conhecimento é utilizada…" / "Knowledge organization is used…" | `description` | **Concatenados num só texto**, resumo em português primeiro, separados por linha em branco | herdada do ridi-dim.xsl (11/12). O campo do VuFind aceita um único valor; a 1ª tentativa, com dois valores, foi rejeitada em 65 de 98 registros | (a) Só o resumo em português; (b) abstract em campo separado (exige personalização) | Aprovada a concatenação, com o português primeiro? | 1.146 registros com resumo (`resumo` em 728, `abstract` em 1.100) | Proposto | |
| RIDI-26 | `dc.description` sem qualificador — `ridi-123456789-107`: "DOI 10.5007/1518-2924.2006v11nesp1p27" | Nenhum (só `allfields`) | Não exibido | herdada do ridi-dim.xsl (11/12) | Exibir como "Nota" | O conteúdo de `dc.description` (notas variadas) deve ser exibido? | 59 registros | Proposto | |
| KOHA-10 | `520 $a` — biblionumber 1: "E-LIS is an open access archive for scientific or technical documents…" | `description` | Não implementado. Padrão do VuFind | padrão do VuFind | — | O padrão atende? | `520` em 51 de 150 (≈5.000) | Proposto | |

### 2.9 Editora e programa

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-27 | `dc.publisher` — `ridi-123456789-1022`: "Instituto Brasileiro de Informação em Ciência e Tecnologia/Universidade Federal do Rio de Janeiro" | `publisher` | Só `dc.publisher` sem qualificador | herdada do ridi-dim.xsl (11/12) | — | Aprovado? | 1.218 registros | Proposto | |
| RIDI-28 | `dc.publisher.program` — "Programa de Pós-Graduação em Ciência da Informação"; `.department` — "Escola de Comunicação"; `.initials` — "IBICT/UFRJ"; `.country` — "Brasil" | Nenhum (só `allfields`) | Não exibidos nem filtráveis | herdada do ridi-dim.xsl (11/12) | Filtro "Programa de pós-graduação"; exibir no registro | O programa de pós-graduação deve virar filtro ou ser exibido? | `program`/`department` em 443; `initials`/`country` em 767 | Proposto | |
| KOHA-11 | `264 $b` — 1014: "Columbia University" | `publisher` | Não implementado. Padrão do VuFind | padrão do VuFind | — | O padrão atende? | `264 $b` em 144 de 150 | Proposto | |

### 2.10 Identificadores e links

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-29 | `dc.identifier.uri` — "http://ridi.ibict.br/handle/123456789/1022" | `url` (1º link) | `http://ridi.ibict.br/` reescrito como **`https://`** | herdada do ridi-dim.xsl (11/12) | Manter `http://` | Aprovado? | 1.251 registros | Proposto | |
| RIDI-30 | (texto dos links) | Exibição | Links exibidos com o **endereço como texto** (o modelo genérico não tem rótulo) | herdada do ridi-dim.xsl (11/12) | Rótulos "Página no RIDI" e "Texto completo (PDF)" (exige personalização do tema) | Quais rótulos usar para os links? | 1.252 registros | Proposto | |
| RIDI-31 | `dc.identifier.isbn` — "978-85-7013-158-4"; `.issn` — "1808-8678" | `isbn`, `issn` | Todos os valores | herdada do ridi-dim.xsl (11/12) | — | Aprovado? | 160 / 442 registros | Proposto | |
| RIDI-32 | `dc.relation.ispartof` — `ridi-123456789-1025`: "Open Repositories 2019"; `dc.citation.volume` "11", `.issue` "14th", `.spage` "147.0" | `container_title`, `container_volume`, `container_issue`, `container_start_page` | 1º valor de cada | herdada do ridi-dim.xsl (11/12) | Tratar números como "147.0" | Aprovado? A página inicial deve ser exibida como "147" em vez de "147.0"? | `ispartof` em 213; `volume` 95, `issue` 187, `spage` 102 (os valores de página vêm com ".0") | Proposto | |
| RIDI-33 | `dc.identifier.doi` — `ridi-123456789-1151`: "10.18255/9788570131584" | Nenhum (só `allfields`) | Não exibido nem transformado em link | herdada do ridi-dim.xsl (11/12) | Link `https://doi.org/<doi>` | O DOI deve aparecer como link? | 157 registros (e outros DOIs em `dc.description`, ver RIDI-26) | Proposto | |
| RIDI-34 | Título + autores | `work_keys_str_mv` | Chaves de agrupamento de versões da mesma obra (recurso do VuFind) | herdada do ridi-dim.xsl (11/12) | Desativar | Deseja agrupar versões da mesma obra? Relevante com o Koha (P4) | 1.252 registros | Proposto | |
| KOHA-12 | `080 $a` — 1014: "025.45CDU(042.3)" (CDU); `090` com subcampos vazios em parte dos registros | Classificação / número de chamada | Não implementado. Proposta: não usar o filtro de número de chamada LC do VuFind (o `090` contém CDU) | proposta pelo Claude no plano do Koha (14/12) | Filtro próprio por classe da CDU | A classificação CDU deve ser exibida ou virar filtro? | `080` em 140 de 150; `090` em 115 de 150 | Proposto | |
| KOHA-13 | `856 $u` — biblionumber 1: "http://eprints.rclis.org/"; link do OPAC `opac-detail.pl?biblionumber=2008` (não vem no OAI) | `url` | Não implementado. Padrão do VuFind: links do `856`. Link para o OPAC não previsto | proposta pelo Claude no plano do Koha (14/12) | Montar o link do OPAC (personalização ou driver ILS, ver KOHA-14) | O registro no VuFind deve levar ao OPAC do Koha? | `856` em 24 de 150 (≈2.300), vários para sites antigos | Proposto | |
| KOHA-14 | `952` (exemplares): não vem no OAI | Exemplares, localização, disponibilidade | Não implementado | proposta pelo Claude no plano do Koha (14/12) | (a) Ativar `include_items` no OAI do Koha; (b) driver ILS em tempo real (`KohaRest`/`KohaILSDI`) | Como mostrar exemplares e disponibilidade? (P3) | 14.609 registros sem informação de exemplar | Proposto | |
| KOHA-15 | `773` — 1278: "Encontro Nacional de Pesquisa em Ciencia da Informacao, 5 $t Anais…" | "Publicado em" (exibição MARC) | Não implementado. Padrão do VuFind | padrão do VuFind | — | O padrão atende? Esses analíticos devem ter tipo próprio (ver KOHA-09)? | `773` em 48 de 150 (≈4.700) | Proposto | |

### 2.11 Arquivos e miniatura

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-35 | Bundle `ORIGINAL` do `xoai` — `ridi-123456789-1022`: `diss_goncalves_jessica_2018.pdf`, `https://ridi.prod.ibict.br/bitstreams/4bde58d6-…/download`, política `Anonymous READ` | `url` (2º link em diante) | Link **direto para o arquivo**: `https://ridi.ibict.br/server/api/core/bitstreams/<uuid>/content`. **Todos** os arquivos do bundle com leitura anônima | tomada pelo Claude na migração xoai (14/12) | (a) Sem link de arquivo (como antes de 14/12); (b) link para a página de download do DSpace (`/bitstreams/<uuid>/download`); (c) só o arquivo principal; (d) só PDF | O VuFind deve oferecer link direto para o arquivo? Para todos os arquivos ou só para o principal? | 1.248 registros; 1.285 arquivos (1.272 PDF, 5 HTML, 4 Word, 1 PowerPoint, 1 JPEG, 2 outros) | Proposto | |
| RIDI-36 | Endereço dos arquivos no `xoai`: `ridi.prod.ibict.br` | Endereço nos links | Reescrito para **`ridi.ibict.br`** (o host antigo redireciona com HTTP 301) | tomada pelo Claude na migração xoai (14/12) | Manter o endereço do `xoai` | `ridi.ibict.br` é o endereço oficial a ser usado nos links? | 1.248 registros | Proposto | |
| RIDI-37 | Bundle `THUMBNAIL` — `diss_goncalves_jessica_2018.pdf.jpg` | `thumbnail` (capa) | 1ª miniatura com leitura anônima, exibida como capa | tomada pelo Claude na migração xoai (14/12) | Sem capa (como antes de 14/12) | A miniatura gerada pelo DSpace deve ser usada como capa? | 1.225 registros | Proposto | |
| RIDI-38 | Bundle `TEXT` (texto extraído do PDF pelo DSpace) | `fulltext` (busca no texto completo) | Não usado | — (proposta em aberto, não implementada) | Indexar o texto completo | Deseja busca dentro do texto dos documentos? | 1.237 registros com texto extraído | Proposto | |

### 2.12 Direitos e acesso

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-39 | `dc.rights` — "Acesso Aberto", "Acesso aberto", "Acesso Embargado"; `ridi-123456789-1414`: "An error occurred on the license name." | Nenhum (só `allfields`) | Não exibido nem filtrável | herdada do ridi-dim.xsl (11/12) | Filtro "Tipo de acesso" (a partir de RIDI-40) | O tipo de acesso deve aparecer como filtro ou no registro? | "Acesso Aberto" 1.218, "Acesso aberto" 34, "Acesso Embargado" 1; mensagens de erro em 7 registros | Proposto | |
| RIDI-40 | `others/access-status` do `xoai` — "open.access", "metadata.only" | Nenhum | Usado só para decidir se há link de arquivo (RIDI-35); o termo `open.access` deixou de ir para a busca geral | tomada pelo Claude na migração xoai (14/12) | Indexar como filtro de acesso | É a fonte certa para "tipo de acesso"? | `open.access` 1.248; `metadata.only` 4 (inclui o embargado `ridi-123456789-408`) | Proposto | |
| RIDI-41 | Arquivo sem permissão anônima (registro embargado `ridi-123456789-408`) | `url` | Nenhum link de arquivo; só o link da página no RIDI | tomada pelo Claude na migração xoai (14/12) | Exibir link com aviso "acesso restrito" | Aprovado omitir arquivos sem acesso público? | 4 registros | Proposto | |

### 2.13 Campos não mapeados

| ID | Campo de origem (exemplo real) | Destino no VuFind | Regra aplicada hoje | Origem da decisão | Alternativas | Pergunta para a equipe | Impacto | Status | Parecer da equipe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RIDI-42 | Lattes: `dc.creator.Lattes` — "http://lattes.cnpq.br/0626741825661121"; `advisor1Lattes`, `refereeNLattes` | Só `allfields` | Não exibidos | herdada do ridi-dim.xsl (11/12) | Link para o Lattes junto ao nome (exige desenvolvimento) | O Lattes deve aparecer na página do registro? | `creator.Lattes` 449; `advisor1Lattes` 443; `referee1Lattes` 420 | Proposto | |
| RIDI-43 | ORCID: `dc.creator.ID` — `ridi-123456789-1488`: "https://orcid.org/0000-0003-3426-5958" | Só `allfields` | Não exibido | herdada do ridi-dim.xsl (11/12) | Link para o ORCID junto ao nome | O ORCID deve aparecer? | `creator.ID` 23 registros; ORCID de orientador/banca em 2 | Proposto | |
| RIDI-44 | `dc.identifier.citation` — `ridi-123456789-100`: "Inclusão Social, v.1, n.2, 2006" | Só `allfields` | Não exibido | herdada do ridi-dim.xsl (11/12) | Exibir como "Citação" | A referência pronta deve aparecer? | 835 registros | Proposto | |
| RIDI-45 | `dc.description.sponsorship` — `ridi-123456789-1479`: "Coordenação de Aperfeiçoamento de Pessoal de Nível Superior; Fundação Carlos Chagas Filho" | Só `allfields` | Não exibido | herdada do ridi-dim.xsl (11/12) | Exibir como "Financiamento" | O financiamento deve aparecer? | 70 registros | Proposto | |
| RIDI-46 | Outros: `dc.title.journal` (7), `dc.publisher.event` (17), `dc.identifier.urlevent` (17), `dc.description.reference` (16), `dc.identifier.publisherurl` (13), `dc.identifier.ror` (12), `dc.identifier.wikidata` (8)… | Só `allfields` | Não exibidos | herdada do ridi-dim.xsl (11/12) | Mapear caso a caso | Algum destes deve ser exibido? | Menos de 20 registros cada | Proposto | |
| RIDI-47 | Blocos técnicos do `xoai`: `bundles`, `others`, `repository`, `license` (licença em base64, checksums, nomes de arquivo) | Nenhum (nem `allfields`) | Excluídos da busca geral | tomada pelo Claude na migração xoai (14/12) | Incluir nomes de arquivo na busca | Aprovado não indexar esses blocos? | 1.252 registros | Proposto | |
| KOHA-16 | `998 $c` — "Priscilla", "Suzelayne" (catalogador, da migração); `003` — "OSt", "BR-BrIBI"; `044`; `336`–`338` | Padrão do VuFind | Não implementado. O padrão indexa em `allfields` só os campos 100 a 900: o `998` (nomes de catalogadores) e o `003` ficam fora da busca; `044` e `336`–`338` são usados apenas como apoio (país, formato) | padrão do VuFind | Exibir algum desses dados | Algum destes campos precisa aparecer? (Recomendação técnica: não; o `998` contém nomes de pessoas da equipe.) | `998` em 113 de 150 (≈11.000) | Proposto | |
| KOHA-17 | Registro presente no Koha e no RIDI | Resultados | Não implementado | — (proposta em aberto) | (a) Mostrar os dois; (b) agrupar por *work keys* (RIDI-34); (c) deduplicação do VuFind (*record merging*) | Duplicatas entre Koha e RIDI devem aparecer uma ou duas vezes? (P4) | A medir após a coleta do Koha | Proposto | |

---

## 3. Perguntas mais importantes (em ordem de prioridade)

| Prioridade | Pergunta | Decisões ligadas | Por que vem antes |
| --- | --- | --- | --- |
| **P1** | **Qual é o vocabulário único de tipos de documento para RIDI + Koha?** Proposta de partida para discussão: a união dos termos atuais ("Artigo", "Dissertação", "Tese", "Livro", "Capítulo de livro", "Trabalho em evento", "Anais de evento", "Apresentação", "Folheto", "Catálogo", "Obra de referência"…). Avaliar a adoção de um vocabulário de referência (COAR *Resource Types*, tipos da BDTD) | RIDI-22, RIDI-23, RIDI-24, KOHA-09 | O filtro "Formato" é compartilhado entre as fontes. Sem vocabulário, cada fonte cria seus próprios termos, e a faceta não funciona como filtro comum. Bloqueia a configuração do Koha |
| **P2** | Quais **mudanças introduzidas na migração `xoai`** são aprovadas: link direto para arquivos, miniatura, papel "Coorientador", rótulo "Membro da banca", conversão `fra` → `fre`? | RIDI-09, RIDI-11, RIDI-21, RIDI-35, RIDI-36, RIDI-37, RIDI-40, RIDI-41, RIDI-47 | Já estão no índice local sem aprovação. Podem ser revertidas (ver [§5](#5-mudanças-da-migração-xoai-que-podem-ser-revertidas)) |
| **P3** | Como o VuFind deve mostrar **exemplares e disponibilidade** do Koha: 952 no OAI ou consulta em tempo real ao Koha? | KOHA-13, KOHA-14 | Define o caminho técnico do Koha e depende da equipe do Koha |
| **P4** | Como identificar as **fontes** e tratar **duplicatas**: nomes de `institution`/`building`/`collection`, e registros presentes no Koha e no RIDI | RIDI-02, RIDI-03, KOHA-02, RIDI-34, KOHA-17 | Define os filtros "Biblioteca"/"Coleção" para todas as fontes |
| **P5** | Quais **papéis de pessoa** exibir e com quais rótulos (orientador, coorientador, banca, editor) | RIDI-08 a RIDI-13 | Afeta 473 registros com orientador e 451 com banca |
| **P6** | Quais dados **hoje invisíveis** devem aparecer: programa de pós-graduação, área CNPq, DOI, Lattes, ORCID, citação, financiamento, tipo de acesso | RIDI-15, RIDI-28, RIDI-33, RIDI-39, RIDI-42 a RIDI-46 | Cada item exige configuração ou desenvolvimento de interface |
| **P7** | **Assuntos**: aceitar as variações de grafia até a correção na origem, ou normalizar no VuFind? Termos em inglês no mesmo filtro? | RIDI-16, RIDI-17, KOHA-06 | 297 grupos de termos variantes no RIDI; problema semelhante esperado no Koha |
| **P8** | **Identificadores permanentes** (`ridi-…`, `koha-…`) | RIDI-01, KOHA-01 | Mudar depois quebra links e favoritos de usuários |

---

## 4. Questões de qualidade na origem

Problemas que **deveriam ser corrigidos no RIDI ou no Koha**, e não contornados no VuFind. Corrigir na origem beneficia todos os sistemas que consomem esses dados (OASISBR, BDTD, Google Acadêmico, outros coletores).

### 4.1 RIDI (DSpace)

| Problema | Exemplo real | Registros afetados | Correção sugerida na origem |
| --- | --- | --- | --- |
| **`dc.rights` com mensagem de erro do DSpace** | `ridi-123456789-1414`: "An error occurred on the license name."; em `dc.rights.uri`: "An error occurred getting the license - uri." | 7 registros (32 ocorrências) | Reprocessar a licença Creative Commons desses itens ou limpar os campos |
| `dc.rights` com variação de caixa | "Acesso Aberto" (1.218) × "Acesso aberto" (34) | 34 registros | Padronizar o termo |
| **Variação de caixa e acento nos assuntos** | "Ciência da Informação" (271), "Ciência da informação" (58), "ciência da Informação" (2), "Ciencia da informação" (1); "Software livre" (38) × "Software Livre" (5) | 297 grupos de termos, 2.340 ocorrências | Padronizar a grafia (edição em lote do DSpace) ou adotar vocabulário controlado/autoridades |
| **Idioma em texto livre** | `dc.language` = "Português" (30), "Inglês" (4), ao lado de códigos `por`, `eng` | 34 registros | Usar sempre o código ISO 639-2 (de preferência em `dc.language.iso`) |
| Idioma com código 639-2/T | `fra` em vez de `fre` | 4 registros | Padronizar a variante usada |
| Tipo de documento sem padrão | "Artigo" (281) × "Artigo de Periódico" (101) | 101 registros | Definir lista fechada de tipos no formulário de depósito (ligado à P1) |
| Registros sem tipo ou sem data | 4 sem `dc.type`; `ridi-123456789-21` sem `dc.date.issued`; 1 com tipo "Outro" | 6 registros | Completar a catalogação |
| Página com ".0" | `dc.citation.spage` = "147.0" | 102 registros | Corrigir os números de página |
| Banca começando em `referee2` | 4 registros com `referee2` sem `referee1` | 4 registros | Renumerar os membros |
| Configuração do DSpace desatualizada | O `xoai` publica o endereço `ridi.prod.ibict.br` e o e-mail `dspace-help@myu.edu` (padrão de instalação) | Todos | Ajustar `dspace.server.url`/`dspace.ui.url` e o e-mail do repositório |

### 4.2 Koha

| Problema | Exemplo real | Registros afetados | Correção sugerida na origem |
| --- | --- | --- | --- |
| **Leader sem relação com o material** | Livro (`942 $c` = 7) com leader `00713ctm…` (`t` = manuscrito); biblionumber 1 com `01254npm…` (`p` = material misto) | Todos: amostra com `p` em 111 e `t` em 39 de 150 | Corrigir a posição 06 do leader (correção em lote por tipo de item) |
| **`008` deslocado** | Biblionumber 103: `0000s1982    xx ||||gr    |0|| 0 eng d` (tamanho errado; o idioma é lido como "r d") | ≈2.700 (28 de 150) | Reconstruir o `008` |
| **Acentos perdidos** | 17637: "Brasilia"; outros: "Avaliacao dos titulos", "Ministerio da Educacao", "Colecao de periodico" | ≈3.700 (38 de 150 com pelo menos uma palavra afetada em título, editora, assunto ou evento) | Revisão de acentuação (pode ser parcialmente automatizada com uma lista de palavras) |
| `003` inconsistente | "OSt", "BR-BrIBI", "BR-BrIBI " (com espaço), "BR-BrlBl" (letra L) | Todos | Padronizar o código da instituição |
| `337` com erro de digitação | "unmidiated" (em vez de *unmediated*) | Todos | Corrigir em lote |
| `baseURL` do OAI-PMH quebrada | `Identify` anuncia `/opac/oai.pl`, que responde 404 | — | Ajustar a configuração do OAI-PMH do Koha |
| Exemplares fora do OAI | Sem `952` | Todos | Ativar `include_items` (se aprovado na P3) |
| Links antigos no `856` | `dici.ibict.br`, `www.ibict.br/bibvirtu/…` | ≈2.300 com `856` (parte fora do ar, a verificar) | Revisão dos links |

---

## 5. Mudanças da migração `xoai` que podem ser revertidas

Estas regras foram introduzidas em 14/12/2026 sem aprovação e **estão ativas no índice local**. Nenhuma foi revertida. A reversão só será feita após confirmação.

| Mudança | Decisão | Como reverter | Precisa reimportar? |
| --- | --- | --- | --- |
| Link direto para os arquivos (PDF etc.) | RIDI-35, RIDI-36 | Remover de `local/import/xsl/ridi-xoai.xsl` o bloco "LINKS … arquivos públicos do bundle ORIGINAL" (o `xsl:for-each` sobre `$public_bitstreams[…='ORIGINAL']`). O link do handle permanece | Sim: os 1.252 registros (~4 min) |
| Miniatura como capa | RIDI-37 | Remover de `ridi-xoai.xsl` o bloco "MINIATURA" (`thumb_uuid` e o campo `thumbnail`) | Sim (pode ser feito na mesma reimportação) |
| Papel "Coorientador" (`ths-co`) | RIDI-09 | (a) Para voltar ao comportamento anterior ("Orientador"): no `ridi-xoai.xsl` e no `ridi-dim.xsl`, trocar `author2_role` `ths-co` por `ths`. (b) Remover `ths-co` de `local/languages/CreatorRoles/pt-br.ini` e `en.ini` | (a) sim; (b) não, só limpar o cache de idiomas |
| Rótulo "Membro da banca" | RIDI-11 | Remover a linha `dgc = "Membro da banca"` de `local/languages/CreatorRoles/pt-br.ini`. Volta a "Membro da comissão de título" | **Não**: basta limpar o cache (`rm -rf local/cache/languages/*`) |
| Conversão `fra` → `fre`, `deu` → `ger` | RIDI-21 | Remover as duas linhas finais de `local/import/translation_maps/ridi_language_map.properties` | Sim (só os 4 registros com `fra`) |
| Exclusão dos blocos técnicos de `allfields` | RIDI-47 | Alterar a seleção de `allfields` no `ridi-xoai.xsl` | Sim |
| **Toda a migração** (voltar ao formato `dim`) | Todas acima | Procedimento em [../ridi/08-migracao-xoai.md §8.7](../ridi/08-migracao-xoai.md#87-voltar-para-o-dim-se-necessário). Atenção: o `ridi-dim.xsl` também recebeu a correção de ORCID (RIDI-12) e o papel `ths-co` | Sim, com nova coleta |

**Não recomendado reverter:** a correção técnica RIDI-12 (endereços ORCID exibidos como nomes de pessoas). Reverter traria de volta um erro visível em 2 registros. Mesmo assim, ela está listada para parecer da equipe.

Comando de reimportação (após qualquer alteração em XSLT ou mapa):

```bash
mv local/harvest/RIDI/processed/*.xml local/harvest/RIDI/
docker compose exec -u www-data web harvest/batch-import-xsl.sh RIDI ridi-xoai.properties
```
