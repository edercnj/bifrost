# Quanto cabe na reserva?

Uma reserva que só fica pronta depois do incidente ajuda na reconstrução. Para mudar uma loja rapidamente, a equipe precisa saber antes se há espaço, dados atualizados, acesso ao parceiro e autoridade para receber novas vendas.

<a id="capacidade"></a>

## Faça a conta da Aurora

Uma reserva de 1.000 vendas/s atende 400 e compromete 200 com outros clientes. Receber mais 350 deixa margem de 50 vendas/s. [Simular outros valores](../operacao.html).

Use o menor limite observado entre conexões, processamento, banco, rede e adquirente para a mistura real de produtos. A conta simplificada acima usa vendas por segundo. No ensaio, refaça o orçamento para consultas, gravações e confirmações. Não some números de naturezas diferentes. Uma rajada de consultas pode esgotar o banco mesmo com poucas vendas.

## Critérios que precisam de medição

| Indicador | Origem e alvo documental | Como evitar uma conclusão falsa |
|---|---|---|
| Latência da autorização | [Padrões](../padroes.html) · p99 regional abaixo de 200 ms | Publicar tempos do gateway e da jornada completa com adquirente. Separar recusas rápidas, erros, canal e carga. |
| Disponibilidade | Caminho transacional ≥ 99,95% ao mês | Definir tentativas válidas, falhas técnicas e recusas comerciais. Não contar “em conferência” como venda concluída. |
| Propagação do mapa | Mudança crítica em menos de 5 s no Heimdall | Medir também quando o último cliente passa a usar o destino correto. |
| Visão central | Atraso de consumo abaixo de 5 s | Exibir a idade do último dado por origem. Relatório atrasado não responde consulta financeira negativa. |
| Cell pronta | [SPEC-033](../SPEC-033.html) · p95 abaixo de 5 min | Medir até transação sintética válida, além da criação do ambiente. |
| Isolamento | Proposta de ensaio com um controle saudável | Fixar antes o volume, janela, margem aceitável e amostra. Comparar p99, taxa de falhas e volume atendido de Ipê durante a rajada. |
| Preservação | Regra de produto | Para cada caso sintético, contar cobranças externas, comprovantes recuperados, pedidos pendentes e desfazimentos sem solicitação. Duplicidade ou desfazimento indevido bloqueia a entrega. |

## Como dimensionar e quando dividir

Aumentar réplicas se a pressão for do processamento. Dividir a Cell se um cliente domina o conjunto. Criar Stamp se o limite físico ou o contrato exigir. A [estimativa histórica](../custos.html) usa ocupação acima de 80% por sete dias para expandir e abaixo de 20% por trinta dias para avaliar drenagem. Esses limiares não resolvem uma rajada hoje.

O modelo antigo cita custo mensal de US$ 1.420, mas os itens com preço explícito somam US$ 770 e o banco varia por Cell. Os US$ 650 restantes carecem de composição. Recalcular por região incluindo gestão, armazenamento, rede, reserva ociosa e quarentena. Dividir o custo pelo número de transações no mesmo período e na mesma moeda. Publicar também custo por venda efetivada. Não usar a estimativa como orçamento.

## Cinco visões para o operador

1. **Global.** Saúde dos Stamps, tráfego migrado, atraso de eventos e restrições ainda não confirmadas.
2. **Stamp.** Vendas e consultas por Cell, filas, banco, acertos de cache e saturação por adquirente.
3. **Venda.** Referência, origem, canal, última evidência externa, conclusão, comprovante e ação pendente.
4. **Contingência.** Idade da pendência mais antiga, volume ocupado, ritmo de drenagem e falhas de recuperação.
5. **Capacidade.** Limite ensaiado, carga atual, compromissos, margem e quais perdas simultâneas a reserva suporta.

Partir dos [painéis históricos](../paineis.html). Usar dimensões limitadas nas métricas e referências de correlação em registros de acesso restrito. Excluir dados brutos do cartão e comprovantes dos registros de diagnóstico.
