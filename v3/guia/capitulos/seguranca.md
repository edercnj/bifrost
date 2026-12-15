# A vida de uma identidade

A primeira venda começa antes de ler o cartão. É preciso provar quem está pedindo, qual loja representa, o que pode fazer e até quando essa prova vale. A ativação de um equipamento, a permissão de um operador e os dados de cartão têm ciclos diferentes.

## Da caixa fechada à primeira conexão

```mermaid
sequenceDiagram
    participant I as Implantação
    participant V as Vanir
    participant C as Aplicação no equipamento
    participant S as Svalinn
    participant H as Huginn
    I->>V: Vincular loja, produto e equipamento
    V-->>C: Código de ativação de uso único
    C->>C: Criar chave local e pedido de certificado
    C->>S: Solicitação com prova de posse e código
    S->>V: Conferir vínculo e situação
    alt Identidade aprovada
      S->>S: Reservar uso, emitir e auditar
      S-->>C: Certificado e cadeia de confiança
      C->>H: Conectar com identidade mútua
      H->>H: Conferir loja, escopo e revogação
    else Exige análise
      S-->>I: Solicitação pendente e motivo
    end
```

**Antes do primeiro certificado.** A [SPEC-030](../SPEC-030.html) prevê código assinado e pedido de certificado. A especificação local do Svalinn também menciona autenticação mútua de inicialização. O certificado definitivo ainda não existe. Fixar no contrato qual identidade de fábrica ou processo de ativação estabelece a confiança inicial em cada canal. Testar um equipamento novo, um reinstalado e um já revogado. Se a resposta de emissão se perder, recuperar a solicitação existente sem consumir outro código nem emitir duas vezes.

## O que cada mecanismo protege

| Material ou operação | Intenção documentada | Quem responde e qual evidência guardar |
|---|---|---|
| Raiz e emissoras intermediárias | Autorizar as identidades da plataforma. O desenho Svalinn separa raiz offline e emissão corrente. | Custódia de segurança. Registrar geração, vigência e participantes. Mudança de raiz exige cerimônia e ensaio de distribuição. |
| Código de ativação | Vanir assina com Ed25519 na SPEC-030. Uso único ligado ao vínculo e validade. | Vanir e Svalinn registram referência e consumo atômico. Não registrar o código em texto. |
| Identidade do equipamento | Certificado X.509 com chave local P-256 no desenho. Conexão autenticada nas duas pontas. | Cliente conserva chave privada. Verificar emissor, vínculo, validade e revogação. |
| Identidade de serviço | Serviço regional solicita certificado por identidade de carga e emissor autorizado. | Validar escopo e renovação. Tratar o aplicativo servidor como integração própria. |
| Assinatura de mapas e regras | ES256 no desenho. Protege conteúdo e procedência. O mapa contém versão e validade. | Assinante e verificador registram identificador de chave, versão, escopo e decisão. |
| Registro de contingência | Huginn propõe AES-256-GCM com gestão de chaves por Vault. | Verificar proteção e capacidade de recuperação após rotação. Falta de chave válida impede aceitar nova escrita nesse modo. |
| Dados da compra | Referência protegida no domínio, uso restrito no conector e proteção do enlace conforme o parceiro. | Comprovar ausência de cartão, trilhas e segredos em registros e filas indevidas. Definir o que pode constar na segunda via. |
| Acesso humano | Keycloak e papéis administrativos. Aprovação distinta em mudanças críticas. | Operações conserva autor, revisor, escopo, versão, motivo e resultado. |

São escolhas documentadas no [Svalinn](../svalinn.html), [Huginn](../huginn.html) e nas [lacunas de segurança](../svalinn-gap-analysis.html). A validação criptográfica e conformidade de produção exigem avaliação própria. O gateway não precisa de uma emissão de certificado global por venda.

## Renovação, revogação e retorno

```mermaid
stateDiagram-v2
    [*] --> Pendente
    Pendente --> Ativa: aprovação e emissão
    Pendente --> Recusada: vínculo ou autorização inválida
    Ativa --> Renovando: janela de renovação
    Renovando --> Ativa: nova identidade testada
    Ativa --> Revogada: risco ou encerramento
    Renovando --> Revogada: suspensão durante a troca
    Ativa --> Expirada: validade terminou
    Revogada --> [*]
    Expirada --> [*]
```

A identidade anterior, se revogada, continua revogada. Reabilitar a loja exige emissão válida. Um bloqueio comercial precisa chegar ao destino mesmo quando o certificado ainda está dentro da validade. Medir publicação, recepção e **última venda aceita após o bloqueio** separadamente. Uma meta de revogação rápida conflita com permissão offline prolongada. Limitar a validade e tratar o intervalo sem confirmação regional como risco visível.

## Cinco decisões que a engenharia precisa fechar

1. **Contrato.** O repositório local traz `/v1/identities/sign` e `/v1/certificate/sign`. A plataforma usa `/api/v1/certificates/sign`. Selecionar o contrato externo por consumidor e provar adaptação em vez de expor três variantes acidentalmente.
2. **Confiança inicial e rotação.** Distribuir chaves públicas antes de passar a usá-las, testar lote desatualizado e prever atualização para equipamentos muito tempo desligados.
3. **Separação.** O perfil da pessoa que aprova uma regra é diferente de quem a escreveu. Verificar permissão mesmo quando o painel estiver usando informação em cache.
4. **Disponibilidade.** Testar indisponibilidade da custódia, expiração de listas, interrupção da distribuição e restauração do serviço. Não considerar uma identidade nova como emitida durante a falha.
5. **Legado.** Preservar a necessidade de política local e auditoria. A adoção de OPA, injeção de componentes auxiliares e hash encadeado precisa de decisão própria. Consenso PoA e a antiga cadeia de blocos permanecem retirados.

[Ver os fluxos individuais de segurança](../trilhas.html#grupo3) · [Consultar cenários de origem](../cobertura.html)
