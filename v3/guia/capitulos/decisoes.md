# Onde as versões discordam

Em caso de conflito, prevalecem as regras de produto esclarecidas nesta conversa. O acervo ao final mantém a redação de origem para auditoria. Os ajustes técnicos abaixo são propostas para validação, sem alteração das especificações originais.

<a id="d1"></a>

## 01 · A demora não pode cancelar uma compra boa

**Conflito de produto.** O [Huginn, seções 3.2 e 5.12](../huginn.html) prevê repetir a operação ou desfazer em outro ambiente. O teste E2E-030 da [SPEC-040](../SPEC-040.html) exige um desfazimento automático quando a resposta atrasa. A lista de interfaces do gateway não define como o cliente recupera o desfecho e o comprovante.

**Correção do roteiro.** Retirar essa expectativa automática do futuro teste. Dividir o caso em resposta perdida com venda existente, inexistência comprovada e situação incerta com pedido explícito de último recurso. Bloquear nova autorização por mera troca de rota. Aferir o efeito no simulador.

<a id="d2"></a>

## 02 · Quem pode confirmar uma venda?

**Conflito de produto.** O [Huginn, seções 3.5, 5.9 e 8](../huginn.html) espera sinal de impressão, trata a confirmação como interna e sugere buscar toda pendência sem horário de confirmação. Uma pendência à espera da loja pode ser confundida com uma confirmação pronta para reenvio.

**Regra atual.** O sistema da loja envia uma segunda requisição quando finaliza. Só depois disso o gateway pode encaminhá-la. A política do parceiro rege a ausência. Exigir que o processo de reenvio acorde antes da conclusão e produza zero mensagens. Depois [simular os dois comportamentos](../confirmacao.html).

## 03 · O mesmo pedido cabe duas vezes no banco

**Incompatibilidade estrutural.** A seção 2.5 do [Huginn](../huginn.html) define a chave por estabelecimento. A seção 3.6 e a [SPEC-021](../SPEC-021.html) incluem `created_at` na unicidade. A17 às 18h e A17 às 18h01 são pares diferentes. A reserva em outro banco também não enxerga essa restrição.

**Proposta.** Reservar a chave por vínculo e tipo de comando antes do envio, manter os eventos em histórico separado e transferir o índice quando mudar o dono. Verificar concorrência, virada do dia, cache vazio, valores divergentes e repetição após migração.

## 04 · A conta de tempo não fecha

No cenário presencial do [Huginn, 3.1–3.2](../huginn.html), três tentativas completas de 12 s e esperas de 1 e 2 s consumiriam **39 s**. O limite interno é 14 s. O [Muninn](../muninn.html) exemplifica 35 s fixos por configuração, que correspondem ao cenário digitado. Versões distintas podem terminar a mesma operação em momentos diferentes.

| Perfil histórico | Parceiro | Gateway | Cliente |
|---|---:|---:|---:|
| Presencial | 12 s | 14 s | 17 s |
| Digitado | 30 s | 32 s | 35 s |
| Transporte | 5 s | 7 s | 10 s |

Proposta de prazo único por intenção com orçamento restante. Retentar somente se couber e houver certeza de que o primeiro envio não produziu efeito, ou garantia contratual equivalente. Em caso de dúvida, consultar. Não confundir tempo limite com meta de latência.

## 05 · O simulador não entende todas as mensagens que o teste exige

| Fonte | Divergência | Prova a produzir no laboratório |
|---|---|---|
| [SPEC-020](../SPEC-020.html) × [SPEC-040, 7.3](../SPEC-040.html) | Uma pede eco `1804/1814`, outra `1800/1810` para 1993. | Selecionar pelo perfil. Testar ambos e a rejeição de um par não habilitado. |
| `IsoMessageHandler.java`, linhas 44–47 e 124–130, em `0d89878` | O despacho local distingue `1100`, `1804`, `1200`, `1420`. Não há caso explícito para `1202` nem `1400` nesse ponto. | Capturar confirmação e desfazimento em mensagens sintéticas. Cobrir `1400/1410`, sem equiparar a `1420/1430`. |
| [SPEC-040](../SPEC-040.html) × [SPEC-042](../SPEC-042.html) | Voucher aparece no caso E2E-005 e também entre produtos adiados. | Distinguir autorização básica de saldo, regras especiais e aprovação parcial. Marcar suporte por variante. |

Separar teste de dialeto de homologação comercial. Uma biblioteca e um simulador podem compartilhar o mesmo erro. Comparar também com vetores independentes e autorizados do parceiro.

## 06 · O registro é imutável ou pode ser atualizado?

Os [padrões globais](../padroes.html) e [ADR-029](../adrs.html) descrevem publicação e tabela de contingência. O [Huginn, 3.6](../huginn.html) promete apenas inserções, mas altera `published_at` nos eventos. A [SPEC-040](../SPEC-040.html) espera publicação por outbox. Uma queda após gravar e antes de publicar é a janela a fechar.

**Proposta.** Gravar evento imutável e pendência de publicação mutável juntos em tabelas distintas. Publicar fora da resposta. Aceitar repetição do evento no consumidor com deduplicação por identificador. Testar interrupção antes do envio e depois do aceite do broker. A solução adiciona escrita e manutenção da fila. [Referência sobre publicação transacional](https://docs.aws.amazon.com/prescriptive-guidance/latest/cloud-design-patterns/transactional-outbox.html).

## 07 · Endereço temporário não transfere o passado

[Muninn](../muninn.html) prevê desvio para uma reserva. A [SPEC-035](../SPEC-035.html) preserva os dados quentes na origem. Os dois caminhos não bastam para descobrir uma venda antiga se a origem sumir. Além disso, a SPEC-035 descreve `x-failover-origin` com Stamp enquanto Huginn 5.12 e 8 esperam Cell apenas em `/reverse`.

**Proposta.** Tornar origem de Stamp e Cell campos distintos, conferir procedência na aplicação e vincular a operação à geração original. Validar com devolução parcial depois da mudança e duas origens potencialmente ativas. O [protocolo de corte](../alocacao.html) recusa promoção insegura.

## 08 · Um cliente problemático pode atingir os demais pelo cache

A [visão geral](../visao.html) separa PostgreSQL por Cell mas compartilha Dragonfly por Stamp. [Heimdall](../heimdall.html) está na gestão global e descreve o mesmo cache do Huginn regional. Nessa configuração a fronteira de falha do cache fica ambígua.

Separar o cache de descoberta dos regionais, conter a rajada antes das consultas caras e colocar a quarentena em infraestrutura separada. Comparar os ambientes com e sem cache. Medir também o efeito no catálogo central.

## 09 · O primeiro serviço depende de quem ainda não nasceu

A [SPEC-030](../SPEC-030.html) requer status e código do Vanir. A [031](../SPEC-031.html) depende da 030. A [033](../SPEC-033.html) depende da 030 e materializa o ambiente esperado por parte das outras. O [índice antigo](../base-v3.html) deixa descoberta e SDK fora dos cartões numerados.

Quebrar o ciclo com identidades sintéticas e contratos de teste. Entregar primeiro a confiança mínima. Depois ligar o cadastro real e provar a integração antes de promover. Criar trabalho explícito para descoberta, SDK, identidade web e recuperação.

## 10 · O canal digital não tem leitor

[Muninn](../muninn.html) inclui web. [Huginn, 2.2 e 5.1](../huginn.html) pede dispositivo vinculado e dados de terminal. Exigir uma maquininha fictícia introduziria dados sem sentido. A proposta é ter identidade autenticada da aplicação vinculada à loja e validar campos por canal. Provar compra web sem dispositivo físico e rejeitar troca de loja.

## 11 · Um recurso não pode ter dois administradores

A [SPEC-003](../SPEC-003.html) coloca Terraform na fundação. [Sindri](../sindri.html) e [SPEC-033](../SPEC-033.html) usam Crossplane e CAPI. Não há conflito se cada recurso tiver um único responsável. Documentar a passagem da fundação para os operadores. Reaplicar os dois planos e verificar se um desfaz o trabalho do outro.

## 12 · O que vale do Svalinn antigo

O acervo local `svalinn/docs/specs/FEATURE-IMPLEMENTATION-MAP.md` inclui consenso PoA. Os [ADRs da plataforma](../adrs.html) e o [histórico](../base-v2.html) retiraram a cadeia anterior. Reaproveitar emissão, rotação, revogação, auditoria e identidades. Não incluir consenso, sidecars opcionais ou contratos legados na primeira venda sem uma necessidade comprovada.
