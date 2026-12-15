# Quem precisa confiar na venda

O Bifrost atende quem cobra, quem integra o caixa e quem toma decisões durante um incidente. A mesma referência da compra deve contar uma história coerente para todos. As pessoas abaixo são exemplos para orientar o desenho.

## No balcão e na retaguarda

| Pessoa | Momento e necessidade | O que vê e pode fazer | Prova de que funcionou |
|---|---|---|---|
| Lia, operadora de caixa | O comprador espera. O terminal perdeu a resposta. | Distinguir autorizada, concluída, recusada e em conferência. Consultar a mesma venda. | Uma segunda consulta não inicia outra cobrança. |
| Raul, comprador | Recebeu uma notificação sem comprovante. | Receber referência e orientação da loja, sem precisar interpretar mensagens bancárias. | Loja e suporte encontram a mesma operação e o desfecho. |
| Eva, gerente da Aurora | Precisa devolver parte de uma venda depois da mudança de ambiente. | Localizar a compra da própria loja e solicitar devolução dentro do saldo. | A soma das devoluções não ultrapassa o valor confirmado. |
| Caio, integrador do caixa | A conexão cai entre envio e resposta. | Guardar a referência antes de enviar, recuperar o estado no reinício e sinalizar conclusão. | Desligar e religar o terminal não cria outra intenção de compra. |

## Quem mantém o serviço

| Pessoa | Decisão sob sua responsabilidade | Limite de atuação e evidência |
|---|---|---|
| Bia, implantação | Validar cadastro, lojas, equipamentos e produtos contratados. | Ativa somente após validação, vínculo e destino utilizável. Guarda o recibo de cada etapa. |
| Nilo, operações | Conter um cliente ruidoso ou retirar uma região de serviço. | Vê destino, espaço disponível, clientes afetados, motivo, aprovações e retorno. Não edita pagamentos. |
| Iara, risco | Restringir um dispositivo ou uma loja. | Registra alcance, duração, condição de revisão e liberação. A reserva também respeita a restrição. |
| Teo, suporte financeiro | Resolver uma aprovação tardia ou dois relatos incompatíveis. | Compara referências do caixa, gateway e adquirente. Escala casos inconclusivos sem presumir estorno. |
| Ana, engenharia de plataforma | Reproduzir a venda e isolar uma falha. | Usa dados sintéticos e mede o efeito sobre uma loja de controle. Entrega evidência repetível. |

## Três formas de integrar a mesma venda

- **POS.** O sistema roda na própria maquininha. Ele apresenta ou imprime o comprovante recebido.
- **PDV com TEF.** O programa do caixa conduz o pagamento. O pinpad lê o cartão. Ele não decide se a compra foi concluída.
- **Comércio eletrônico.** A aplicação da loja se integra sem leitor físico. Ela recupera a venda pelo mesmo identificador e apresenta o comprovante digital.

## O fio que une as telas

```mermaid
sequenceDiagram
    actor Comprador
    participant Loja as Sistema integrado
    participant Gateway as Bifrost
    participant Adquirente
    Comprador->>Loja: Compra de R$ 100
    Loja->>Gateway: Pedido A17 da Aurora
    Gateway->>Adquirente: Autorizar A17
    Adquirente-->>Gateway: Venda autorizada
    Gateway-->>Loja: Dados da autorização e da via
    Loja->>Loja: Finalizar etapa local
    Loja->>Gateway: Confirmar A17
    Gateway->>Adquirente: Comunicar confirmação
    Gateway->>Gateway: Verificar efetivação conforme contrato
    Gateway--xLoja: Resposta perdida
    Loja->>Gateway: Consultar A17
    Gateway->>Gateway: Recuperar prova e comprovante
    Gateway-->>Loja: Venda efetivada e comprovante de A17
    Loja-->>Comprador: Via impressa ou digital
```

**Proposta de experiência.** A tela de suporte separa pedido recebido, envio ao parceiro, resposta, conclusão e eventual devolução. Exibe o horário da última atualização e o ambiente de origem. Dados atrasados aparecem como atrasados. O identificador de atendimento é opaco e restrito à loja.

A interface de consulta pós-falha é uma lacuna da base. O [Portal operacional](../SPEC-034.html) cobre acompanhamento e administração. A recuperação pelo sistema integrado precisa do [contrato de consulta](../venda.html).
