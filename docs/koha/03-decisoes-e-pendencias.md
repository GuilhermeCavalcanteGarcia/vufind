# 3. Decisões, pendências e perguntas para a equipe

## 3.1 Decisões técnicas

Propostas que constam do plano ([02](02-plano-de-implementacao.md)). Podem ser revistas, mas é preciso decidir antes da coleta completa.

| # | Decisão | Proposta | Alternativa | Observação |
| --- | --- | --- | --- | --- |
| 1 | Formato de coleta | `marcxml` | `oai_dc` | `oai_dc` perde autoria, CDU, notas e tipo de item |
| 2 | Caminho de importação | SolrMarc (`batch-import-marc.sh`) | XSLT (`koha.xsl`) | SolrMarc dá a exibição MARC completa do VuFind ([02, comparação](02-plano-de-implementacao.md#visão-do-fluxo)) |
| 3 | ID no VuFind | `koha-<biblionumber>` (`999 $c`) | `001` (padrão do VuFind) | O `001` é o número antigo do PHL |
| 4 | Identificação da fonte | `institution = Ibict`, `building = Biblioteca do Ibict`, `collection = Catálogo da Biblioteca` | — | Mesmo padrão do RIDI (`institution = Ibict`, `building = RIDI`). A faceta "Biblioteca" (`building`) separa as fontes |
| 5 | Formato (faceta) | `942 $c` com mapa próprio, vocabulário alinhado ao RIDI | Leader (padrão) | O leader do acervo está errado ([01 §1.6](01-analise-da-fonte.md#16-problemas-de-qualidade-que-afetam-o-vufind)) |
| 6 | Nome do tipo `4` ("Evento") | "Anais de evento" | "Evento" (como no Koha) ou "Trabalho em evento" (como no RIDI) | No Koha o item é o volume; no RIDI é o trabalho |
| 7 | Classificação | Manter a CDU no registro e não usá-la nas facetas de número de chamada LC | Criar faceta de CDU (campo dinâmico) | Depende do interesse da biblioteca |
| 8 | Recorte do acervo | Coletar tudo | Esconder tipos na interface (`[HiddenFilters]`) ou criar sets no Koha | Não há sets hoje |

## 3.2 Perguntas para a equipe da biblioteca / Koha

| # | Pergunta | Por quê | Impacto se não resolvido |
| --- | --- | --- | --- |
| 1 | **É possível ativar a inclusão de exemplares (952) no OAI-PMH?** (preferência `OAI-PMH:ConfFile`, opção `include_items`) | Sem 952, o VuFind não mostra localização, cota do exemplar nem situação (emprestado/disponível) | O registro aparece sem informação de exemplar; o usuário precisa ir ao OPAC |
| 2 | Alternativa ao item 1: **disponibilidade em tempo real** via driver ILS do VuFind: `KohaRest` (exige plugins habilitados e o plugin *koha-plugin-rest-di* no Koha; ver `config/vufind/KohaRest.ini`) ou `KohaILSDI` (usa o ILS-DI do Koha, que precisa ser habilitado, e **também acesso direto ao banco do Koha**; ver `config/vufind/KohaILSDI.ini`) | Mostra exemplares e situação atualizados, além de reservas e renovações para usuários autenticados | Exige acesso à API do Koha e credenciais; o VuFind só tem um driver ILS por instância (ou `MultiBackend`) |
| 3 | O **link para o OPAC** (`opac-detail.pl?biblionumber=`) deve aparecer em todos os registros? | O OAI não traz esse link; o VuFind exibe os links do `856` e os do driver ILS | Sem driver ILS, é preciso adaptar o template/driver para montar o link a partir do ID |
| 4 | Há **plano de correção do catálogo migrado do PHL**? Leader, `008` deslocado (~19%), texto sem acento (~25% dos registros com pelo menos uma palavra afetada) | São problemas da origem: o VuFind contorna o leader e o idioma, mas não corrige acentos | Facetas de assunto duplicadas ("Colecao"/"Coleção") e exibição sem acento |
| 5 | A `baseURL` do `Identify` (`/opac/oai.pl`) responde **404**. Pode ser corrigida para `/cgi-bin/koha/oai.pl`? | Outros coletores (BDTD, OASISBR, agregadores) podem usar a `baseURL` anunciada | Não afeta o VuFind (usa a URL do `oai.ini`) |
| 6 | Por que o `GetRecord` do `biblionumber` 2008 em `marcxml` retorna **HTTP 403**? | Provável regra de WAF; se atingir uma página de `ListRecords`, a coleta para | Risco de interrupção da coleta completa ([01 §1.8](01-analise-da-fonte.md#18-comportamento-do-servidor)) |
| 7 | Os nomes dos tipos de item no VuFind podem diferir dos do Koha ("Anais de evento", "Vídeo", "Documento eletrônico")? | Unificar a faceta "Formato" com o RIDI | Faceta com vocabulários diferentes por fonte |
| 8 | Itens que estão **no Koha e no RIDI** (ex.: teses do PPGCI catalogadas nos dois) devem aparecer uma vez ou duas? | O VuFind pode agrupar versões da mesma obra (*work keys*) ou deduplicar (*record merging*) | Resultados duplicados na busca |
| 9 | O `856` aponta para sites antigos (`dici.ibict.br`, `www.ibict.br/bibvirtu`). Há revisão de links prevista? | Links quebrados na interface | Usuário encontra links fora do ar |

## 3.3 Riscos

| Risco | Probabilidade | Mitigação |
| --- | --- | --- |
| 403 do WAF interrompendo a coleta completa | Baixa a média (1 ocorrência em 150 `GetRecord`; 0 nas páginas de `ListRecords` testadas) | Retomar pelo `last_state.txt`; levar o caso à equipe do Koha (pergunta 6) |
| Faceta "Formato" poluída por códigos `942 $c` novos | Média (o mapa reflete a tabela de 14/12/2026) | Conferência após cada importação (§2.6 do plano) |
| `id` sem prefixo (sintaxe do `pattern_map`) | Baixa | Conferido no teste com 1 registro (§2.4 do plano) |
| Duplicidade Koha × RIDI | A medir | Pergunta 8; medir sobrepondo títulos após a importação completa |
| Volume maior que o do RIDI (~14,6 mil × 1,25 mil) | — | O ambiente local suporta; o tempo de importação via SolrMarc é menor por registro |

## 3.4 Relação com o RIDI

O que já está pronto e se reaproveita ([../ridi/07 §7.4](../ridi/07-pendencias.md#74-relação-com-a-integração-do-koha)):

- ambiente Docker com VuFind, Solr e MariaDB, e o caminho SolrMarc testado;
- convenções: seção no `oai.ini`, prefixo de ID por fonte (`ridi-`, `koha-`), configuração em `local/`, `building` como identificador da fonte;
- método de validação: `--test-only`/importação de 1 registro, perfil dos metadados **sobre a coleção completa**, comparação de contagens com a origem.

O que é diferente no Koha:

| | RIDI | Koha |
| --- | --- | --- |
| Formato | `xoai` (DSpace) | `marcxml` |
| Importação | `import-xsl.php` + `ridi-xoai.xsl` | SolrMarc + `marc_koha.properties` |
| Driver de exibição | `SolrDefault` | `SolrMarc` |
| Exclusões | `transient`: recoleta completa periódica | `persistent`: incremental basta |
| Sets | 21 (comunidades e coleções) | Nenhum |
| Volume | 1.263 | 18.050 (14.609 ativos) |
| Página OAI | 100 registros | 50 registros, sem `completeListSize` |
