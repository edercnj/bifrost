# Como nasce um novo ambiente

Criar um lojista não deve significar criar um cluster para ele. O cadastro aproveita capacidade pronta quando o contrato permite. A plataforma abre espaço novo em resposta à demanda, ao isolamento contratado ou à falta de uma reserva independente.

## Da necessidade à disponibilidade

```mermaid
flowchart TD
    A["Cadastro ou tendência de carga"] --> B{"Cabe com as reservas atuais?"}
    B -->|Sim| C["Vanir reserva destino existente"]
    B -->|Não| D{"O limite é só processamento?"}
    D -->|Sim| E["Brokkr aumenta réplicas e mede"]
    E --> B
    D -->|Não| F{"Stamp tem espaço e isolamento?"}
    F -->|Sim| G["Brokkr cria Cell"]
    F -->|Não| H{"Orçamento e região aprovados?"}
    H -->|Não| I["Registrar demanda não atendida"]
    H -->|Sim| J["Sindri provisiona Stamp"]
    J --> K["Rede, cluster, identidade e operação"]
    K --> G
    G --> L["Banco, quotas, Huginn e testes"]
    L -->|Pronto| C
    L -->|Falha| M["Manter fora do mapa e reconciliar"]
    C --> N["Heimdall divulga destino assinado"]
```

**Controle de repetição.** O desenho representa uma reavaliação após escala. Na implementação, atingir o teto, esgotar o prazo ou deixar de melhorar encerra a tentativa local. O controlador deve reavaliar o gargalo e avançar para outra Cell ou declarar capacidade insuficiente. Nunca repetir indefinidamente uma expansão que não resolve o problema.

## Contrato entre os operadores

| Etapa | Responsável e entrada | Saída verificável | Interrupção e retomada |
|---|---|---|---|
| Fundação | Plataforma aplica o plano revisado da [SPEC-003](../SPEC-003.html) | Estado remoto, rede, permissões e dependências da gestão | Trava de estado, nova comparação antes de retomar, sem dupla administração do mesmo recurso |
| Expansão | Sindri recebe necessidade de região, provedor e tamanho | Recurso Stamp identificado, condições e identificador de trabalho | Quando houver criação parcial, conciliar pelo identificador antes de pedir mais recursos |
| Instalação | Ambiente recém-criado recebe operadores, ingresso, cache, identidade e observabilidade | Stamp pronto e capacidade anunciada | Se faltar confiança ou conectividade, não anunciar |
| Materialização | Brokkr recebe modelo e orçamento de Cell | Banco próprio, políticas de rede, quotas, serviço, sondas e telemetria | Reexecutar sem duplicar recursos. Cell incompleta fica fora de circulação |
| Ativação | Vanir cruza capacidade, vínculos e restrições | Atribuição versionada e mapa assinado | Sem confirmação de versão e capacidade, não prometer o destino |
| Retirada | Operação aprova drenagem | Sem novas atribuições, histórico recuperável e pendências tratadas | Impedir remoção se ainda existir responsabilidade financeira |

O [contrato de recursos da SPEC-033](../SPEC-033.html) define as máquinas de estado originais. Um Stamp pode atingir o teto e continuar processando a carga atual. Uma Cell pronta para servir não está automaticamente autorizada a receber qualquer cliente.

## Ensaio mínimo de independência

Monte A para clientes saudáveis, Q para contenção e B para reserva. Documente região, rede, cluster, máquinas, banco, cache, canal da adquirente e serviços globais compartilhados. Mantenha quatro integrações ruidosas em Q, um controle em A e uma reserva pré-aquecida em B. Compare capacidade com cache frio. Provoque a perda de A sem promover Q como reserva. Depois simule indisponibilidade da gestão durante um corte. Registrar clientes atingidos, vendas pendentes e tempo de recuperação em cada caso.

[Fluxos de infraestrutura](../trilhas.html#grupo1) · [Dimensionamento](../operacao.html) · [Evacuação](../incidentes.html)
