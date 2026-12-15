# Onde uma falha deve parar

A loja tem um endereço preferencial. O sistema integrado recebe uma lista curta de destinos permitidos e usa o primeiro saudável que possa atender àquela operação. Dentro do destino, várias cópias do gateway podem repartir o trabalho.

## Três níveis, dois caminhos

```mermaid
flowchart TB
 subgraph G["Gestão global · Stamp-MGMT"]
 V["Vanir · cadastro e destino"] --> H["Heimdall · mapa"]
 S["Svalinn · identidade"] -->|assinatura| H
 I["Sindri · capacidade"] --> V
 K["Kafka global"] --> R["Relatórios e suporte"]
 end
 H -. descoberta .-> M["Muninn · terminal"]
 subgraph A["Stamp regional · rede e cluster"]
 B["Brokkr"] -. cria .-> C["Cell A1 · Huginn"]
 B -. cria .-> D["Cell A2 · Huginn"]
 C --> P[("Banco A1")]
 D --> Q[("Banco A2")]
 C --> L["Dragonfly compartilhado"]
 D --> L
 end
 I -. provisiona .-> B
 M == compra ==> C
 C == ISO 8583 ==> X["Adquirente"]
 P -. publicação assíncrona .-> K
```

A linha forte acompanha uma compra. As linhas pontilhadas representam preparação ou propagação. Uma loja já ativada deve continuar usando configuração válida enquanto a gestão estiver fora. Inscrever uma nova loja, mudar o destino ou recuperar dados vencidos exige outro caminho.

**Cell** é a unidade de processamento com seu banco. **Stamp** é o conjunto físico que compartilha rede, cluster e parte dos serviços. Um segundo Stamp oferece uma reserva para falha desse conjunto. A separação só vale para recursos efetivamente independentes.

## Quem responde por quê

| Componente e lugar | Entrada → saída | Estado próprio e limite de responsabilidade |
|---|---|---|
| [Muninn](../muninn.html) · integração | Identidade, mapa e pedido → requisição autenticada | Guarda referência e mapa válido. Escolhe entre destinos permitidos. Não escolhe adquirente. |
| [Heimdall](../heimdall.html) · gestão | Destinos e saúde → mapa assinado com validade | Mantém cópia descartável do mapa. Não altera o cadastro. |
| [Vanir](../vanir.html) · gestão | Cadastro e capacidade → vínculo do estabelecimento, regras e versões | Dono de lojas, terminais, produtos, tabelas e residência. Não participa de cada autorização. |
| [Svalinn](../svalinn.html) · gestão e emissor regional | Pedido de identidade ou assinatura → certificado, lista de revogações ou assinatura | Administra confiança com Vault. Não decide política comercial. |
| [Sindri](../sindri.html) · gestão | Necessidade regional → Stamp preparado ou drenado | Reconcilia infraestrutura física, capacidade e saúde. Não move o histórico de vendas. |
| [Brokkr](../brokkr.html) · Stamp | Modelo de Cell → ambiente pronto e observado | Cria namespace, quotas, rede, PostgreSQL e Huginn. Informa prontidão. Vanir autoriza o vínculo. |
| [Huginn](../huginn.html) · Cell | Pedido da loja → resultado e eventos | Mantém intenção, ciclo da venda, comunicação com adquirente e pendências. Não calcula repasse bancário. |

**Como a pilha se encaixa.** A base prevê Java 21 com Quarkus nos serviços, Go nos dois operadores e SDKs por plataforma. REST/JSON com OpenAPI cobre a administração e a borda. O conector do Huginn usa b8583 sobre TCP. PostgreSQL com CloudNativePG guarda fatos. Dragonfly é cache compartilhado no Stamp. Kafka distribui mudanças e alimenta relatórios. [Padrões da base](../padroes.html).

## O que fica ao redor

- **b8583 e simulador.** A [biblioteca](../SPEC-010.html) interpreta mensagens conforme o dialeto. O [simulador](../SPEC-020.html) faz o papel da adquirente em teste. Rodar o simulador em produção não faz parte do desenho.
- **Portal, BFF e CLI.** O [Portal](../SPEC-034.html) lê uma visão consolidada pelo backend de interface. A linha de comando inicia operações auditadas usando as mesmas autoridades. Nenhum dos dois grava diretamente no banco de vendas.
- **Relatórios.** O consumidor central projeta eventos por identificador e versão. Ele informa sua defasagem. A ausência de um evento no relatório não prova que uma compra falhou.
- **O que ficou no passado.** Yggdrasil cedeu lugar ao armazenamento por Cell. O protocolo de Mimir entra no Huginn. Liquidação e repasse de Forseti ficam fora do escopo. [Histórico de decisões](../adrs.html).

## A fronteira é tão forte quanto o recurso compartilhado

| Falha provocada | Impacto que se quer limitar | O que pode atravessar a fronteira |
|---|---|---|
| Cliente dispara requisições | Só sua fila e sua cota | Pool, conexões, CPU e cache sem orçamento individual |
| Banco de A1 para | Lojas de A1 | Corrida para a mesma reserva, ou dependência síncrona de A1 em A2 |
| Dragonfly satura | Stamp A | Aumento simultâneo de consultas a todos os bancos locais |
| Cluster A perde rede | Stamp A | Mesma zona, saída de rede ou provedor de acesso no Stamp B |
| Uma adquirente fica lenta | Operações daquela rota | Filas, threads ou conexões comuns a todas as rotas |
| Mapa global incorreto | Lote que recebeu a mudança | Uma publicação única que alcança todas as integrações |

**Proposta de redução de risco.** Publicar mudanças por grupo de lojas, limitar concorrência por cliente e parceiro, testar com cache frio e parar a expansão se a loja de controle piorar. Isolamento de banco sozinho não satisfaz esse teste.
