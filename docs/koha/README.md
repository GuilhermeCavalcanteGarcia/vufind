# Integração Koha → VuFind (planejamento)

> Fonte: **catálogo da Biblioteca do Ibict** (Koha), via OAI-PMH.
> Endpoint: `https://catalogo.biblioteca.ibict.br/cgi-bin/koha/oai.pl`
> Situação em 14/12/2026: **endpoint analisado; coleta e indexação ainda não implementadas.**
> Base: VuFind 11.1.0 (este repositório) e o ambiente local descrito em [../ridi/01-ambiente-local.md](../ridi/01-ambiente-local.md).

Esta pasta registra **o que já se sabe sobre a fonte** e **os próximos passos** para colocá-la no VuFind, ao lado do RIDI ([../ridi/](../ridi/README.md)). A teoria geral (OAI-PMH, SolrMarc, caso ENAP) está em [../integration.md §5.4](../integration.md).

## Resumo

| Item | Situação |
| --- | --- |
| Endpoint OAI-PMH | Público, sem autenticação, protocolo 2.0. `deletedRecord = persistent` |
| Formatos | `marcxml` (= `marc21`) e `oai_dc`. **Usar `marcxml`** |
| Sets | Nenhum: só é possível coletar o catálogo inteiro |
| Volume | **18.050 identificadores: 14.609 ativos e 3.441 excluídos** (varredura de 14/12/2026) |
| Paginação | 50 registros por página, **sem `completeListSize`**: cerca de 362 páginas |
| Qualidade do MARC | Registros migrados do PHL (`999 $b PHL2MARC21 1.1`), com problemas que afetam o VuFind: leader sem relação com o tipo, `008` deslocado em ~19%, títulos sem acento em parte do acervo ([01 §1.6](01-analise-da-fonte.md#16-problemas-de-qualidade-que-afetam-o-vufind)) |
| Exemplares (952) | **Não vêm no OAI**: sem localização, cota de exemplar nem disponibilidade |
| Tipo de item (942 $c) | Presente em 100% da amostra; tabela de 28 códigos obtida do OPAC (`4` = Evento, `7` = Livro…) |
| Caminho de importação recomendado | **SolrMarc** (`batch-import-marc.sh`), com propriedades próprias para o Koha ([02](02-plano-de-implementacao.md)) |

## Documentos

| Arquivo | Conteúdo |
| --- | --- |
| [01-analise-da-fonte.md](01-analise-da-fonte.md) | `Identify`, formatos, volume, paginação, identificadores, perfil do MARC (amostra aleatória de 150), problemas de qualidade, comportamento do servidor |
| [02-plano-de-implementacao.md](02-plano-de-implementacao.md) | Passo a passo: `oai.ini`, propriedades do SolrMarc, mapas de tradução (prontos), teste, coleta completa, validação, agendamento |
| [03-decisoes-e-pendencias.md](03-decisoes-e-pendencias.md) | Decisões técnicas a tomar, perguntas para a equipe da biblioteca, riscos |

## Próximos passos (visão geral)

| # | Etapa | Depende de | Detalhe |
| --- | --- | --- | --- |
| 1 | Criar a configuração do SolrMarc para o Koha (`import_koha.properties`, `marc_koha.properties`, mapas) | — | [02 §2.2–2.3](02-plano-de-implementacao.md#22-propriedades-do-solrmarc) |
| 2 | Seção `[KOHA]` no `oai.ini` e **coleta de teste** (com `--from`, porque o Koha entrega primeiro os excluídos) | — | [02 §2.1](02-plano-de-implementacao.md#21-coleta-localharvestoaiini) |
| 3 | Teste de importação e conferência no Solr e na interface | 1, 2 | [02 §2.4](02-plano-de-implementacao.md#24-teste-com-poucos-registros) |
| 4 | Coleta e importação **completas** (~18 mil registros) | 3 | [02 §2.5](02-plano-de-implementacao.md#25-coleta-e-importação-completas) |
| 5 | **Perfil dos metadados sobre a coleção completa** e ajustes | 4 | Lição do RIDI: defeitos só apareceram com a coleção inteira |
| 6 | Facetas e convivência com o RIDI (`building`, coleção, formato) | 4 | [03 §3.1](03-decisoes-e-pendencias.md#31-decisões-técnicas) |
| 7 | Exemplares/disponibilidade: incluir 952 no OAI **ou** driver ILS | Equipe do Koha | [03 §3.2](03-decisoes-e-pendencias.md#32-perguntas-para-a-equipe-da-biblioteca--koha) |
| 8 | Agendamento (cron) junto com o RIDI | 4 | [02 §2.7](02-plano-de-implementacao.md#27-agendamento) |

Os passos 1 a 5 podem ser feitos agora, sem depender de ninguém. O passo 7 e as correções de qualidade na origem dependem da equipe da biblioteca.
