# Antes da primeira venda

A integradora Ponte contratou o Bifrost para a Rede Aurora. A filial 05 terá um caixa com leitor de cartão e a rede também vende pela internet. Ambas as integrações precisam de identidade, produtos habilitados e um destino que esteja pronto.

## Do cadastro à primeira rota

```mermaid
sequenceDiagram
    participant P as Portal ou API
    participant V as Vanir
    participant I as Sindri e Brokkr
    participant S as Svalinn
    participant H as Heimdall
    participant C as Integração
    P->>V: Iniciar cadastro
    V-->>P: 202 e identificador de acompanhamento
    V->>V: Validar cadastro e vínculos
    V->>I: Consultar espaço e preparar destino
    I-->>V: Cell pronta
    V->>H: Publicar atribuição
    C->>S: Solicitar identidade
    S->>V: Validar vínculo e situação
    S-->>C: Identidade emitida
    H->>S: Assinar mapa
    C->>H: Consultar destino do vínculo
    H-->>C: Mapa válido com reserva
    C->>C: Verificar mapa e configuração
```

1. **Receber.** Vanir expõe `POST /api/v1/merchants/onboarding/pj` e a variante `/pf`. Um `202` entrega `command_id`. Acompanhar validação cadastral e aprovação. Falha transitória do provedor permanece pendente, sem ativação implícita. [SPEC-031](../SPEC-031.html).
2. **Situar.** Vincular integradora, estabelecimento, filial e canais autorizados. Consultar capacidade do Sindri. Se um retrato antigo sugerir disponibilidade, exigir confirmação da reserva antes de aceitar tráfego. Brokkr materializa o ambiente e anuncia prontidão. [SPEC-033](../SPEC-033.html).
3. **Identificar.** No fluxo de dispositivo, a chave nasce no equipamento. Svalinn recebe pedido de certificado e código de ativação assinado por Vanir, reserva o código uma vez, valida o vínculo e emite a identidade. Exercitar reutilização, rotação e revogação. [SPEC-030](../SPEC-030.html).
4. **Configurar.** Vanir versiona produtos, limites, regras, custos, bandeiras e dados de leitura. Eventos de alteração invalidam cópias locais. A versão nova só entra após validação completa. Falta de versão compatível impede a ativação do produto afetado. [SPEC-032](../SPEC-032.html).
5. **Descobrir.** O cliente consulta `GET /api/v1/topology/merchants/{id}`, verifica assinatura, validade e vínculo, e escolhe o destino. A extensão por integradora e filial precisa integrar a chave do mapa e do cache. [Heimdall](../heimdall.html).

## Mesmo gateway, entradas diferentes

| Canal | Onde vive a integração | Particularidade antes de cobrar |
|---|---|---|
| POS | Aplicação embarcada | Inicializar tabelas, selecionar produto e apresentar via em tela ou papel. |
| PDV com TEF | Programa do caixa e sua integração de pagamentos | Associar referência do pedido do PDV ao resultado. Pinpad faz a leitura. Reinício do leitor não cria nova compra. |
| Loja virtual | Servidor da loja ou intermediário autorizado | Proposta de identidade de aplicação vinculada à loja e ao canal. Não exigir leitor, segredo no navegador ou evento de impressão. |

Para cartão com chip ou aproximação, os identificadores das aplicações aceitas (AID), as chaves públicas (CAPK) e as faixas de cartões (BIN) têm versões. O cliente consulta alterações, valida o conjunto e troca a cópia local de uma vez. Se houver crédito e débito, o comprador escolhe e o gateway verifica compatibilidade. [Detalhe de leitura e inicialização](../muninn.html).

## Contratos entre os componentes

| Fato | Quem declara → quem reage | Se repetir, atrasar ou faltar |
|---|---|---|
| `CellUp` em `bifrost.infra.cells` | Brokkr → Vanir e descoberta | Conferir geração e prontidão real. Não mover uma loja só porque a Cell existe. |
| `HomeAssigned` em `bifrost.masterdata.changes` | Vanir → Heimdall | Ignorar versões antigas e reconciliar lacunas com o cadastro. |
| `MasterDataChanged` | Vanir → Huginn e consumidores | Validar versão e conteúdo, descartar duplicata e recarregar conjunto se faltar versão. |
| Revogação e assinatura | Svalinn → serviços e borda | Atualizar listas e chaves. Medir defasagem nas reservas. Explicitar validade máxima offline. |
| `StampEvacuated` em `bifrost.infra.stamps` | Sindri → Vanir e Heimdall | Recalcular sobreposição de saúde, invalidar mapa, preservar residência. |

**Condição de saída do piloto.** Uma venda sintética pode começar quando o cadastro estiver aprovado, o vínculo reconhecido no destino e a configuração verificada. A loja não precisa esperar o Portal completo para provar a integração. Uma interface de teste pode representar o operador.
