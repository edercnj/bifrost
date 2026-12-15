# O que fazer quando algo para

Primeiro descubra a extensão da falha. Uma adquirente lenta não exige mudar uma região inteira. Uma região fora do ar não torna todas as suas compras antigas inexistentes.

## Guia do plantão

| Sinal observado | Primeira ação | O que observar para voltar |
|---|---|---|
| Uma integração faz consultas em rajada | Limitar consultas por origem, preservar capacidade de venda e mover o alvo para Q1. | Confirmar vendas em Q1, filas dos vizinhos e consumo dos serviços comuns. Reintroduzir um grupo por vez. |
| Suspeita de fraude | Bloquear novas vendas do alvo, isolar também na reserva e registrar o alcance. | Exigir revisão de risco e confirmações de aplicação. Manter canal de investigação separado. |
| Uma adquirente está lenta | Conter conexões por parceiro. Usar outra rota só para uma intenção ainda não enviada ou comprovadamente sem efeito. | Validar sondas, poucas chamadas de teste e taxa de respostas. Conferir pedidos em trânsito. |
| A1 não responde | Descobrir se falhou o acesso ou o processamento. Consultar compras enviadas. Promover reserva apenas após verificar autoridade e capacidade. | Conferir ausência de escrita dupla, origem dos pedidos e desfechos tardios. |
| Cache compartilhado cai | Limitar simultaneidade de leituras no banco por Cell, juntar buscas iguais e priorizar venda e recuperação. | Medir fila do banco durante retorno com cache frio. |
| Kafka ou relatórios param | Preservar fatos e pendências locais. Marcar atraso na tela. Aplicar limite de armazenamento. | Drenar com orçamento, comparar identificadores e totais, rejeitar eventos repetidos. |
| Gestão global indisponível | Permitir somente escopos conhecidos com configuração, identidade e autoridade ainda válidas. Congelar novas alocações. | Conciliar versões antes de liberar alterações. Renovar sem aceitar versões regressivas. |
| PostgreSQL local indisponível | Sem registro alternativo comprovado, não aceitar nova venda naquela Cell. Avaliar reserva para novas intenções. | Reconciliar o meio alternativo, chaves e valores antes de normalizar. |

## Evacuação temporária de um Stamp

```mermaid
flowchart LR
 A["Confirmar falha"] --> B{"Há reserva apta?"}
 B -->|Não| C["Conter carga e escalar"]
 B -->|Sim| D["Drenar origem"]
 D --> E["Verificar autoridade"]
 E --> F["Assinar nova rota"]
 F --> G["Medir vendas na reserva"]
 G --> H["Restaurar em etapas"]
```

1. Identificar o Stamp e os clientes atingidos. Medir tráfego de referência e capacidade real das reservas. Abrir incidente, registrar motivo e dois aprovadores distintos no fluxo manual.
2. Sindri aceita a evacuação e entra em drenagem. Vanir registra indisponibilidade sobre o cadastro. A residência original permanece intacta. A proposta acrescenta a [verificação de autoridade](../alocacao.html) por vínculo antes de liberar escrita.
3. Heimdall retira o destino indisponível e publica mapas assinados. Medir tanto a adoção da versão quanto as vendas efetivamente atendidas. Uma queda de demanda não equivale a migração.
4. A [SPEC-035](../SPEC-035.html) mira mais de 99% do tráfego deslocado em até dez minutos **após o comando**. O tempo de percepção e o período de tolerância da automação vêm antes. Se a propagação falhar, conservar a drenagem, suspender novas mudanças e escalar.
5. Após pelo menos 15 minutos de saúde estável, validar estado, pedidos pendentes e mapa. Retornar em grupos com versão maior. Observar outros 15 minutos, comparar atribuições e manter acesso às compras feitas na reserva.

Para o modo automático, a base considera perda do sinal de vida por mais de três minutos, erros acima de 5% por cinco minutos ou p99 acima de um segundo por dez minutos. Há mais dez minutos de tolerância. Limita a uma evacuação automática por hora, exige pelo menos 50% de capacidade global restante e pausa com mais de três Stamps em alerta. **Antes de automatizar**, provar capacidade no destino específico e independência do monitor. O percentual global sozinho não resolve.

## Contingência de registro e risco financeiro

O [Huginn, seção 3.4](../huginn.html) descreve SiP, processamento em contingência com registro local criptografado. Separar dois experimentos. No primeiro, a adquirente continua respondendo e o registro muda de meio. No segundo, alguém assume risco de liberar sem resposta externa. O segundo exige política explícita e fica fora do piloto.

**Ensaio do primeiro modo.** Derrubar o banco, garantir um único dono por registro alternativo, interromper o processo após gravar e recuperar o volume em outra instância autorizada. Reproduzir entradas por ordem, validar integridade e deduplicar antes de publicar. A base propõe parar em 90% de ocupação e retomar abaixo de 70%. Simular volume cheio, acesso indisponível e perda completa do volume. Sem prova de durabilidade, reportar perda possível e manter o modo desativado.

## Quando dois lados discordam

Uma resposta positiva tardia pode cruzar com um pedido de desfazimento já enviado. Agrupar por vínculo, compra, referência externa e comando. Reter os dois fatos, suspender novas ações financeiras automáticas e consultar a adquirente. Se não houver desfecho, abrir caso com responsável, idade e próxima consulta. Encerrar com prova do resultado final, sem usar a ordem de chegada dos eventos como critério financeiro.
