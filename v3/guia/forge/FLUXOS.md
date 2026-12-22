# Fluxos por domínio

## Fundação e infraestrutura

Plataforma · Sindri, Brokkr, Terraform e operação

### F001 · Montar o laboratório local

Desenvolvedor inicia ambiente vazio.

1. Verificar pré-requisitos
2. Iniciar dependências
3. Carregar dados fictícios
4. Testar venda

**Exceção** · Porta ocupada interrompe antes de criar recursos.

**Aceite** · Repetir a subida sem duplicar dados. Derrubar uma dependência e identificar o componente indisponível.

SPEC-001 · OP02

### F002 · Criar um serviço no padrão da plataforma

Equipe precisa de um novo componente.

1. Escolher Java ou Go pelo papel
2. Aplicar contratos
3. Executar controles de qualidade

**Exceção** · Contrato ou dependência proibida impede promoção.

**Aceite** · Um serviço de cada tipo passa no exemplo mínimo. Violação proposital das fronteiras impede a integração.

SPEC-002 · OP01, OP02

### F003 · Iniciar infraestrutura de uma região

Nova região foi aprovada.

1. Criar estado versionado
2. Preparar rede e cluster
3. Instalar operadores
4. Validar dependências

**Exceção** · Duas alterações concorrentes disputam a mesma região. Uma espera ou aborta.

**Aceite** · Reaplicar o plano sem mudanças inesperadas e identificar o responsável por cada recurso.

SPEC-003 · OP09, OP11

### F004 · Incluir outro provedor de nuvem

Região precisa de um segundo domínio físico.

1. Mapear capacidades equivalentes
2. Validar residência e dependências
3. Preparar destino
4. Ensaiar corte

**Exceção** · Mesma dependência regional nas duas nuvens impede declarar independência.

**Aceite** · Demonstrar continuidade com provedor original indisponível e lista de dependências comuns.

SPEC-003 · OP09, OP11

### F005 · Provisionar Stamp automaticamente

Capacidade regional insuficiente após expansão local.

1. Avaliar métricas e orçamento
2. Reservar capacidade
3. Criar rede e cluster
4. Anunciar prontidão

**Exceção** · Orçamento ou limite de provedor excedido mantém solicitação pendente e alerta operações.

**Aceite** · Um único Stamp pronto para duas notificações iguais. Simular falha entre criação e anúncio.

SPEC-033 · OP11

### F006 · Criar Cell sob demanda

Vanir não encontra destino apto.

1. Aplicar modelo
2. Criar banco e limites
3. Iniciar Huginn
4. Validar venda sintética
5. Anunciar Cell

**Exceção** · Banco ou política de isolamento ausente impede publicar a Cell.

**Aceite** · Confirmar uma Cell utilizável, medir tempo e reiniciar o operador sem criar uma segunda.

SPEC-033 · OP11

### F007 · Aumentar réplicas e dividir uma Cell

Carga cresce de forma sustentada.

1. Comparar CPU e filas
2. Ampliar réplicas se couber
3. Separar cliente dominante quando necessário

**Exceção** · Gargalo está no banco e adicionar cópias só aumenta contenção.

**Aceite** · Medir filas e capacidade antes e depois. Exigir corte seguro ao separar o cliente.

brokkr · OP11

### F008 · Recuperar uma criação interrompida

Operador reinicia no meio da preparação.

1. Reler intenção
2. Inventariar recursos existentes
3. Completar somente o que falta

**Exceção** · Origem de um recurso incerta impede adotá-lo ou removê-lo.

**Aceite** · Interromper em cada fase. Uma única associação final e nenhum anúncio prematuro.

SPEC-033 · OP11

### F009 · Corrigir desvio de configuração

Estado observado diverge do modelo.

1. Classificar diferença
2. Reaplicar configuração gerenciada
3. Conferir prontidão

**Exceção** · Mudança de dono da Cell exige migração própria.

**Aceite** · Detectar desvio de quota e proibir troca implícita do titular.

SPEC-033 · OP11

### F010 · Substituir cluster em uso

Plataforma prepara nova versão.

1. Criar paralelo
2. Testar grupo pequeno
3. Transferir por grupos
4. Observar
5. Drenar anterior

**Exceção** · Aumento de erros pausa expansão e mantém o último ambiente comprovado.

**Aceite** · Verificar consultas e confirmações antigas após retorno com geração maior.

sindri · OP11, OP14

### F011 · Drenar e aposentar capacidade

Stamp ocioso e plano de saída aprovado.

1. Parar novas alocações
2. Transferir clientes
3. Conferir pendências
4. Liberar dependências na ordem

**Exceção** · Venda pendente ou histórico inacessível impede retirada definitiva.

**Aceite** · O recurso continua protegido até haver acesso às compras antigas e nenhuma escrita residual.

SPEC-033 · OP11

### F012 · Evacuar automaticamente

Monitor confirma perda prolongada.

1. Detectar
2. Aguardar tolerância
3. Verificar margem e limites
4. Acionar retirada

**Exceção** · Múltiplos alertas correlacionados exigem avaliação humana.

**Aceite** · Simular quarto alerta simultâneo e garantir que a automação pare sem retirar mais Stamps.

SPEC-035 · OP14

### F013 · Recuperar a gestão global

Gestão principal indisponível.

1. Identificar último estado válido
2. Promover réplica autorizada
3. Reconciliar catálogo
4. Renovar distribuição

**Exceção** · Sem autoridade única, manter mudanças congeladas.

**Aceite** · Conferir versões e vínculos antes de reabrir cadastro. Medir tempo e perda real de dados.

padroes · OP14, OP15

## Lojistas, lojas e equipamentos

Equipe de cadastro · Vanir, Svalinn e canais clientes

### F014 · Cadastrar lojista pessoa jurídica

Empresa solicita operação.

1. Validar documentos e sócios
2. Consultar cadastro
3. Definir produtos e limites
4. Atribuir destino

**Exceção** · Dados inválidos impedem ativação e indisponibilidade externa mantém pendência.

**Aceite** · Testar documento inválido, repetição do comando e ativação única com evidência de validação.

SPEC-031 · OP10

### F015 · Cadastrar lojista pessoa física

Profissional solicita credenciamento.

1. Validar identificação
2. Aplicar regra etária do produto
3. Registrar análise
4. Publicar cadastro

**Exceção** · Requisito de elegibilidade ausente gera negativa explicada.

**Aceite** · Exercitar as duas fronteiras de idade previstas pela spec com dados fictícios.

SPEC-031 · OP10

### F016 · Retomar análise cadastral

Serviço de validação volta a responder.

1. Localizar comando
2. Consultar resultado
3. Retomar do último marco
4. Notificar conclusão

**Exceção** · Uma resposta antiga não reabre cadastro encerrado.

**Aceite** · Injetar resposta repetida e fora de ordem. Verificar histórico único.

SPEC-031 · OP10

### F017 · Atribuir destino sem consulta atual

Sindri não responde durante cadastro.

1. Ler retrato permitido
2. Marcar escolha provisória
3. Revalidar capacidade
4. Ativar

**Exceção** · Retrato vencido ou sem espaço impede uma promessa de venda.

**Aceite** · Restabelecer Sindri e reconciliar sem sobrealocação.

SPEC-031 · OP10

### F018 · Abrir filial e vincular integradora

Matriz ativa solicita nova loja.

1. Registrar filial
2. Associar canais
3. Herdar restrições
4. Testar destino

**Exceção** · Conflito de vínculo exige revisão antes da ativação.

**Aceite** · Criar filial sob integradora contida e preservar o isolamento desde o primeiro pedido.

vanir · OP10, OP13

### F019 · Mudar produto ou limite

Responsável autorizado muda contrato.

1. Validar permissão
2. Versionar regra
3. Propagar
4. Confirmar adoção

**Exceção** · Consumidor atrasado não pode ampliar permissão com dado obsoleto.

**Aceite** · Bloquear produto recém-removido e preservar consulta das vendas antigas.

vanir · OP10

### F020 · Suspender e reativar lojista

Situação cadastral ou risco exige suspensão.

1. Registrar motivo
2. Bloquear entrada
3. Revogar vínculos aplicáveis
4. Reavaliar e reemitir

**Exceção** · Reativar cadastro não revalida automaticamente certificados revogados.

**Aceite** · Testar tentativa na reserva e retorno apenas com identidade apta.

SPEC-031 · OP10, OP13

### F021 · Encerrar cadastro e tratar retenção

Cliente deixa a plataforma.

1. Fechar novas vendas
2. Resolver pendências
3. Encerrar vínculos
4. Aplicar política de retenção aprovada

**Exceção** · Pendência ou obrigação de guarda impede descarte indevido.

**Aceite** · Identificar o mínimo preservado sem reativar acesso operacional.

SPEC-031 · OP10

### F022 · Mudar endereço cadastral

Lojista comunica mudança de endereço.

1. Validar alteração
2. Reavaliar região
3. Agendar mudança física se necessária

**Exceção** · Endereço novo não autoriza mover dados silenciosamente.

**Aceite** · No legado Vanir, relocation é separado da evacuação. Provar que alteração simples não move vendas. Extensão futura.

SPEC-031 · OP10

### F023 · Transferir titularidade

Mudança formal de responsável.

1. Receber documentos
2. Verificar novo titular
3. Delimitar vigência
4. Rever identidades

**Exceção** · Novo titular não herda automaticamente acesso ao histórico restrito.

**Aceite** · Separar acessos antes e depois da vigência. Extensão de ciclo de vida reservada na SPEC-031.

SPEC-031 · OP10

### F024 · Provisionar smartphone

Loja autoriza aplicativo móvel.

1. Registrar aplicação e vínculo
2. Solicitar identidade
3. Baixar configuração
4. Finalizar venda digital

**Exceção** · Troca de aparelho requer novo vínculo validado.

**Aceite** · Provar conclusão sem impressora e revogação do vínculo antigo.

vanir · OP10

### F025 · Provisionar POS embarcado

Lojista recebe equipamento.

1. Cadastrar identificador e capacidades
2. Emitir ativação
3. Carregar tabelas
4. Testar operação

**Exceção** · Equipamento já vinculado a outra loja exige processo de transferência.

**Aceite** · Uma ativação por equipamento e rejeição de produto incompatível.

vanir · OP10

### F026 · Provisionar servidor de comércio eletrônico

Integradora solicita acesso sem leitor.

1. Registrar aplicação
2. Definir escopo de lojas
3. Emitir identidade de serviço
4. Testar operação web

**Exceção** · Credencial não representa autorização geral para toda filial.

**Aceite** · Provar compra e recuperação sem terminal físico e sem troca indevida de loja.

vanir · OP10

### F027 · Instalar PDV com TEF e pinpad

Caixa precisa capturar cartão.

1. Vincular PDV
2. Verificar leitor e versão
3. Associar pedido
4. Iniciar conexão

**Exceção** · Reinício do pinpad não perde a referência do PDV.

**Aceite** · Conferir o vínculo e a versão com GIX. Remover o pinpad após autorização e recuperar a mesma operação no caixa.

muninn · OP08, OP12

### F028 · Ativar equipamento pela primeira vez

Dispositivo vinculado ainda não tem identidade definitiva.

1. Gerar chave local
2. Solicitar certificado
3. Validar código e posse
4. Receber cadeia
5. Testar conexão

**Exceção** · Código expirado, consumidor errado ou limite de equipamentos atingido impede emissão.

**Aceite** · Duas ativações concorrentes com o mesmo código produzem no máximo um certificado válido.

SPEC-030 · OP09

### F029 · Trocar equipamento ou desativar acesso

Aparelho perdido ou substituído.

1. Revogar identidade antiga
2. Conferir propagação
3. Provisionar novo vínculo
4. Recuperar pendências autorizadas

**Exceção** · Equipamento antigo não recupera acesso ao voltar à rede.

**Aceite** · Validar rejeição na origem e na reserva e continuidade das compras da loja.

SPEC-030 · OP09

## Confiança, criptografia e autorização

Segurança e plataforma · Svalinn, Vault, Vanir, Heimdall e consumidores

### F030 · Estabelecer a raiz de confiança

Plataforma inicia nova cadeia.

1. Validar raiz sob custódia
2. Preparar emissor intermediário
3. Distribuir conjunto público
4. Verificar consumidores

**Exceção** · Cadeia inválida impede prontidão de emissão.

**Aceite** · Consumidor autorizado valida a cadeia e um conjunto de outra origem é rejeitado.

svalinn · OP09, OP12

### F031 · Aprovar manualmente uma identidade

Política encaminha solicitação para análise.

1. Registrar solicitação
2. Atribuir revisor
3. Aprovar ou negar com justificativa
4. Notificar solicitante

**Exceção** · Revisor sem perfil ou duas decisões concorrentes não emitem credencial adicional.

**Aceite** · Repetir aprovação e rejeição concorrentes, conferir decisão final e auditoria.

SPEC-030 · OP09

### F032 · Renovar certificado de dispositivo

Chegou a janela de renovação.

1. Autenticar identidade atual
2. Validar nova solicitação
3. Emitir
4. Testar troca
5. Retirar anterior

**Exceção** · Identidade já revogada exige nova ativação conforme política.

**Aceite** · Validar troca sem interromper pagamento e recusa fora da janela permitida.

SPEC-030 · OP09

### F033 · Revogar uma identidade

Perda, encerramento ou decisão de risco.

1. Registrar motivo e série
2. Revogar
3. Distribuir
4. Confirmar aplicação

**Exceção** · Série desconhecida pede investigação e repetição legítima é idempotente.

**Aceite** · Comparar primeira e segunda solicitação e medir tempo até a última reserva rejeitar.

SPEC-030 · OP09, OP13

### F034 · Revogar todas as identidades de um lojista

Vanir anuncia suspensão.

1. Congelar novas emissões
2. Enumerar vínculos
3. Revogar em lotes
4. Reconciliar faltantes

**Exceção** · Erro parcial não libera o lojista. Retomar apenas os pendentes.

**Aceite** · Suspender durante uma ativação e conferir ausência de credencial apta após convergência.

SPEC-030 · OP09, OP13

### F035 · Publicar lista completa e atualizações de revogação

Mudou a situação de um certificado.

1. Gerar versão assinada
2. Publicar
3. Distribuir diferenças
4. Conferir idade

**Exceção** · Diferença sem base correspondente exige buscar conjunto íntegro.

**Aceite** · Omitir uma atualização e provar recuperação integral sem retroceder a versão.

svalinn · OP09, OP12

### F036 · Consultar situação de certificado

Serviço precisa validar situação atual.

1. Localizar emissor e série
2. Consultar estado disponível
3. Conferir validade da resposta

**Exceção** · Estado desconhecido ou informação antiga não equivale a identidade válida.

**Aceite** · Comparar revogado, válido, desconhecido e expirado com a política aprovada.

svalinn · OP09, OP12

### F037 · Dar identidade a um serviço

Novo processo precisa se comunicar.

1. Conferir domínio e namespace
2. Solicitar certificado de serviço
3. Entregar
4. Renovar

**Exceção** · Divergência entre identidade solicitada e ambiente impede emissão.

**Aceite** · Renovar durante execução e rejeitar uso da identidade de outra Cell.

svalinn · OP09, OP12

### F038 · Autorizar conexão entre serviços

Um serviço chama outro.

1. Conferir cadeia das partes
2. Vincular identidade ao papel
3. Verificar operação permitida

**Exceção** · Certificado válido sem autorização não executa a ação.

**Aceite** · A mesma identidade lê o recurso permitido e recebe recusa na operação restrita.

svalinn · OP09, OP12

### F039 · Identificar operador de um Stamp

Novo Stamp requer ações privilegiadas.

1. Vincular identidade ao Stamp
2. Registrar papel
3. Assinar ação permitida
4. Auditar

**Exceção** · Vínculo revogado impede novas ações do operador.

**Aceite** · Provar isolamento entre Stamps. Identidade de operador não reativa consenso PoA.

svalinn · OP09, OP12

### F040 · Assinar mapa de topologia

Destino de lojista mudou.

1. Fixar versão e validade
2. Assinar conteúdo
3. Publicar com identificação da chave
4. Verificar no cliente

**Exceção** · Chave desconhecida ou assinatura incompatível impede uso do mapa.

**Aceite** · Alteração do destino após assinatura é rejeitada no teste de contrato.

svalinn · OP09, OP12

### F041 · Assinar e aprovar regra de roteamento

Analista altera política de adquirente.

1. Validar escopo
2. Revisar por outra pessoa
3. Assinar
4. Ativar por grupo

**Exceção** · Quem propõe não aprova sozinho. Regra inválida nunca substitui a última válida.

**Aceite** · Duas identidades diferentes ficam na trilha e a versão efetiva aparece no resultado.

svalinn · OP09, OP12

### F042 · Retirar artefato assinado

Regra ou mapa publicado precisa ser invalidado.

1. Marcar revogação
2. Notificar consumidores
3. Invalidar cópias
4. Emitir substituto

**Exceção** · Assinatura antiga correta não anula revogação conhecida.

**Aceite** · Verificar rejeição do artefato revogado e aplicação da nova versão.

svalinn · OP09, OP12

### F043 · Rotacionar chave de assinatura

Chegou a troca programada.

1. Publicar chave pública nova
2. Validar adoção
3. Trocar assinante
4. Retirar chave anterior no prazo

**Exceção** · Cliente desatualizado impede encerramento prematuro da transição.

**Aceite** · Ensaiar cliente atrasado e observar versão e identificador de chave aceitos.

svalinn · OP09, OP12

### F044 · Rotacionar emissor intermediário

Certificados precisam de nova cadeia.

1. Preparar emissor
2. Distribuir confiança
3. Migrar emissões
4. Encerrar emissão antiga

**Exceção** · Falha de distribuição suspende expansão.

**Aceite** · Consumidores reconhecem ambas as cadeias durante a transição autorizada.

svalinn · OP09, OP12

### F045 · Substituir raiz em emergência

Autoridade determina troca da raiz.

1. Abrir incidente
2. Aplicar aprovação conjunta
3. Distribuir confiança substituta
4. Revalidar identidades

**Exceção** · Não restaurar automaticamente uma raiz retirada por comprometimento.

**Aceite** · Evidenciar cadeia ativa e alcance de clientes ainda não atualizados.

svalinn · OP09, OP12

### F046 · Recuperar serviço de chaves

Serviço de custódia fica indisponível.

1. Suspender emissão
2. Acionar recuperação autorizada
3. Conferir integridade
4. Retomar por etapas

**Exceção** · Sem quórum ou sem estado confiável a emissão continua fechada.

**Aceite** · Restaurar cópia isolada e comparar séries, revogações e capacidade de validar artefatos existentes.

svalinn · OP09, OP12

### F047 · Proteger a capacidade de emissão

Pico de ativações simultâneas.

1. Classificar por origem
2. Aplicar orçamento
3. Priorizar operações críticas
4. Orientar nova tentativa

**Exceção** · Uma origem saturada não pode consumir toda a fila de revogação.

**Aceite** · Medir emissão e revogação durante rajada, conferir que a fila crítica continua atendida.

svalinn · OP09, OP12

### F048 · Controlar acesso a dados transacionais

Gateway prepara chamada ao parceiro.

1. Verificar autorização
2. Resolver referência protegida quando necessária
3. Limitar uso ao conector
4. Descartar conteúdo temporário

**Exceção** · Serviço indisponível impede prosseguir com dados incompletos.

**Aceite** · Inspecionar registros e rastros sintéticos. Nenhum dado de cartão em claro em telemetria.

SPEC-004 · OP01, OP09, OP15, OP13

### F049 · Proteger o registro de contingência

Banco indisponível em ensaio autorizado.

1. Obter contexto de proteção válido
2. Registrar com integridade
3. Verificar leitura
4. Drenar

**Exceção** · Falha de integridade ou acesso à chave mantém registro isolado para apuração.

**Aceite** · Reiniciar durante rotação e ler registros de ambas as versões uma vez.

huginn · OP09, OP15

### F050 · Revisar risco e exceções de entrega

Novo componente ou mudança crítica.

1. Atualizar riscos
2. Atribuir responsável
3. Verificar evidências
4. Expirar exceções

**Exceção** · Controle obrigatório indisponível não concede aprovação.

**Aceite** · Repetir com evidência ausente e exceção vencida. Ambas impedem promoção.

SPEC-004 · OP01, OP09, OP15

### F051 · Auditar uma ação privilegiada

Operador muda política ou confiança.

1. Registrar agente e motivo
2. Vincular mudança e resultado
3. Verificar integridade
4. Disponibilizar para revisão

**Exceção** · Falha de registro de ação sensível exige escalonamento.

**Aceite** · Rastrear uma alteração até sua autorização original sem expor material confidencial.

svalinn · OP09, OP12

## Configuração, descoberta e leitura

Integração e cadastro · Vanir, Heimdall, Muninn e Huginn

### F052 · Importar tabelas iniciais

Ambiente novo precisa de dados de referência.

1. Importar marcas, categorias, aplicações, chaves, tags e faixas
2. Conferir relações
3. Publicar versão

**Exceção** · Sobreposição ou referência ausente interrompe publicação.

**Aceite** · Repetir a importação, preservar o mesmo AID em redes distintas e rejeitar intervalos de cartão conflitantes.

SPEC-032 · OP10

### F053 · Trocar chaves públicas de leitura

Chave de aplicação próxima do vencimento.

1. Preparar nova versão
2. Distribuir com transição
3. Verificar dispositivos
4. Retirar expirada

**Exceção** · Equipamento atrasado deve atualizar antes de usar a aplicação afetada.

**Aceite** · Validar coexistência e retirada da chave expirada. Compartilhar apenas CAPKs idênticas com cobertura completa para aproximação.

SPEC-032 · OP10

### F054 · Atualizar catálogo de cartões e produtos

Novo intervalo ou modalidade.

1. Validar faixa
2. Gravar nova versão
3. Invalidar cópia regional
4. Sincronizar cliente

**Exceção** · Versão pulada exige carga completa sem retrocesso.

**Aceite** · O mesmo cartão encontra o novo produto em cliente e gateway após propagação.

SPEC-032 · OP10

### F055 · Inicializar tabelas do terminal

Primeiro uso ou retorno após longo período.

1. Consultar versões
2. Obter diferenças
3. Validar integridade
4. Trocar conjunto local

**Exceção** · Falha intermediária não mistura gerações de tabelas.

**Aceite** · Conferir TLI, TLR, TLE e versão final com GIX. Interromper um lote e repetir com versão atual sem recarga.

SPEC-032 · OP10

### F056 · Descobrir a primeira rota

Cliente ainda sem mapa confiável.

1. Encontrar ponto de descoberta
2. Pedir mapa do vínculo
3. Validar
4. Armazenar e conectar

**Exceção** · Descoberta alternativa não autoriza destino sem assinatura válida.

**Aceite** · Iniciar sem cache e confirmar que consulta uma única loja autorizada.

heimdall · OP12

### F057 · Operar com descoberta indisponível

Cliente conhecido perde acesso à gestão.

1. Conferir validade local
2. Usar destino apto
3. Atualizar com esperas distribuídas

**Exceção** · Validade vencida ou autoridade incerta interrompe novas intenções.

**Aceite** · Simular retorno simultâneo de muitos clientes e medir pico no serviço de descoberta.

muninn · OP08, OP12

### F058 · Selecionar produto no cartão múltiplo

Comprador pode usar crédito ou débito.

1. Consultar faixa
2. Mostrar opções permitidas
3. Registrar escolha
4. Validar no gateway

**Exceção** · Produto divergente do cartão é recusado antes da adquirente.

**Aceite** · Selecionar cada opção e conferir rota e produto distintos, sem troca silenciosa.

muninn · OP08, OP12

### F059 · Ler cartão com contato

Cliente insere cartão.

1. Selecionar aplicação
2. Obter dados do componente de leitura
3. Solicitar autorização
4. Encaminhar retorno ao leitor

**Exceção** · Leitura incompleta não vira compra digitada automaticamente.

**Aceite** · Escolher uma rede de PP_AIDTABINFO, conferir GOX e FCX com retorno do emissor e interromper após autorização sem nova venda.

muninn · OP08, OP12

### F060 · Ler cartão por aproximação

Cliente aproxima cartão ou dispositivo.

1. Identificar capacidade
2. Receber resultado de leitura
3. Validar dados
4. Usar perfil compatível

**Exceção** · Pedido de outro meio de leitura precisa de tratamento explícito.

**Aceite** · Distinguir prazos de transporte e varejo. Testar CAPKs distintas e impedir uso de tabela compartilhada incompleta.

muninn · OP08, OP12

### F061 · Processar entrada digitada ou alternativa

Canal indica modalidade sem leitura de chip.

1. Verificar permissão por modalidade
2. Exigir dados próprios do canal
3. Aplicar perfil

**Exceção** · Capacidade incompatível impede autorização.

**Aceite** · Ausência de campo de chip é aceita só em modo que não o exige. Alternativa de leitura é registrada.

huginn · OP05, OP06, OP15

### F062 · Atualizar contexto de uma loja

Vanir altera vínculo, regra ou custo.

1. Versionar alteração
2. Publicar evento
3. Invalidar contexto
4. Recarregar no destino

**Exceção** · Mensagem repetida ou antiga não substitui versão recente.

**Aceite** · Comparar destinos primário e reserva e correlacionar a versão usada em cada venda.

vanir · OP10

### F063 · Aplicar mudança obrigatória da adquirente

Parceiro publica alteração com data de vigência.

1. Conferir revisão
2. Preparar pacote e vigência
3. Homologar
4. Ativar por grupo

**Exceção** · Versão inválida conserva perfil anterior se ainda permitido.

**Aceite** · Executar antes e depois da virada. Operações abertas conservam referências do perfil original.

SPEC-044 · OP16

## Autorização e produtos

Cliente integrado e adquirência · Cliente, Huginn, b8583 e parceiro

### F064 · Escolher adquirente por política e custo

Há mais de uma rota comercial.

1. Eliminar rotas proibidas
2. Comparar prioridade e custo
3. Registrar escolha
4. Fixar perfil

**Exceção** · Sem rota apta retornar indisponibilidade sem envio.

**Aceite** · Variar custo e disponibilidade. Uma rota mais barata mas proibida nunca vence.

huginn · OP05, OP06, OP15, OP01

### F065 · Vender no crédito à vista

Comprador escolhe pagamento único.

1. Validar valor e produto
2. Autorizar
3. Emitir via
4. Confirmar conclusão

**Exceção** · Recusa não gera confirmação.

**Aceite** · Cruzar valor, moeda e referências no comprovante e na resposta externa.

huginn · OP05, OP06, OP15, OP01

### F066 · Parcelar no crédito

Loja informa quantidade e modalidade.

1. Validar limites
2. Distinguir parcelamento de loja e emissor
3. Autorizar
4. Confirmar

**Exceção** · Quantidade inválida ou parcelas em débito não seguem para o parceiro.

**Aceite** · Comparar duas modalidades e verificar código e quantidade no perfil acordado.

huginn · OP05, OP06, OP15

### F067 · Vender no débito

Comprador escolhe débito.

1. Checar elegibilidade
2. Enviar débito
3. Tratar resposta
4. Concluir na loja

**Exceção** · Saldo insuficiente é recusa comercial, sem nova rota automática.

**Aceite** · Recusa mantém um só envio e nenhuma confirmação.

huginn · OP05, OP06, OP15

### F068 · Recusar por regra local

Operação excede limite ou vínculo não corresponde.

1. Identificar solicitante
2. Avaliar produto e regra
3. Comunicar recusa

**Exceção** · Contexto indisponível não pode liberar uma regra desconhecida.

**Aceite** · Nenhuma mensagem externa para vínculo inválido ou produto não permitido.

SPEC-040 · OP05, OP06, OP07

### F069 · Recuperar de lentidão do parceiro

Fila da adquirente cresce.

1. Limitar chamadas
2. Isolar rota lenta
3. Testar recuperação
4. Reabrir gradualmente

**Exceção** · Depois de possível envio, não repetir a venda por outra rota sem prova.

**Aceite** · Contar uma autorização mesmo com resposta tardia e preservar o fluxo dos demais parceiros.

SPEC-040 · OP05, OP06, OP07

### F070 · Expirar ou cancelar pré-autorização

Reserva não será capturada.

1. Localizar reserva
2. Arbitrar contra captura
3. Solicitar liberação
4. Acompanhar desfecho

**Exceção** · Liberação inconclusiva entra em fila de conferência.

**Aceite** · Captura concorrente e expiração não podem consumir a mesma reserva duas vezes.

SPEC-041 · OP17

### F071 · Autorizar voucher e informar saldo

Benefício aceito no estabelecimento.

1. Validar categoria e modalidade
2. Autorizar
3. Interpretar saldo quando disponível
4. Concluir

**Exceção** · Combinação não permitida não segue para o autorizador.

**Aceite** · Distinguir alimentação de refeição, saldo zero de saldo ausente e recusa de aprovação.

SPEC-042 · OP18

### F072 · Vender por facilitador

Subestabelecimento opera via parceiro.

1. Validar cadastro e vigência
2. Montar dados específicos
3. Autorizar
4. Identificar vendedor no retorno

**Exceção** · Subestabelecimento ausente ou suspenso não transaciona.

**Aceite** · Cobrir débito, crédito parcelado e voucher. Conferir que os dados privados de cada modalidade coexistem.

SPEC-042 · OP18

### F073 · Registrar entrada em transporte

Passageiro aproxima cartão na entrada.

1. Validar operador e categoria
2. Selecionar autorização diferida
3. Registrar toque
4. Vincular viagem

**Exceção** · Varejo comum não pode solicitar modalidade exclusiva do transporte.

**Aceite** · Distinguir valor diferido previsto de uma venda comum com valor inválido.

SPEC-042 · OP18

### F074 · Fechar viagem e agregar tarifa

Chegou a saída ou o fim da janela.

1. Localizar entradas
2. Eliminar repetições
3. Calcular valor contratado
4. Enviar fechamento

**Exceção** · Evento fora de ordem fica pendente até ter vínculo válido.

**Aceite** · Repetir o mesmo toque e obter uma única composição de cobrança.

SPEC-042 · OP18

### F075 · Recuperar dívida de transporte

Uma tarifa ficou em aberto.

1. Buscar dívida
2. Solicitar recuperação
3. Aplicar valor aprovado
4. Preservar saldo pendente

**Exceção** · Aprovação parcial só vale no fluxo e no perfil que a preveem.

**Aceite** · Executar aprovação integral, parcial e recusa. Verificar saldo em cada etapa.

SPEC-042 · OP18

## Protocolo e laboratório

Equipe de integração · b8583, simulador e Huginn

### F076 · Montar e ler campos de valor

Modelo de negócio precisa virar bytes.

1. Selecionar tipo
2. Formatar tamanho e sinal
3. Codificar
4. Decodificar

**Exceção** · Campo excedente ou representação não permitida falha antes do envio.

**Aceite** · Verificar BCD ímpar, preenchimento e valor máximo previsto sem perda.

SPEC-010 · OP03, OP01

### F077 · Interpretar mapas de presença

Mensagem contém campo acima de 64.

1. Ler mapa primário
2. Verificar mapa secundário
3. Percorrer campos presentes

**Exceção** · Mapa inconsistente ou dados insuficientes produzem erro de formato.

**Aceite** · Comparar posição após desativar o último campo do segundo mapa.

SPEC-010 · OP03

### F078 · Ler campos compostos

Perfil contém estruturas aninhadas.

1. Identificar formato
2. Separar comprimento
3. Decodificar subcampos
4. Validar limites

**Exceção** · Campo truncado não consome bytes do próximo campo.

**Aceite** · Testar estrutura posicional, bits internos e comprimentos de tags em uma e várias posições.

SPEC-010 · OP03

### F079 · Carregar novo dialeto

Engenharia fornece definição versionada.

1. Ler configuração
2. Resolver herança e sobrescritas
3. Validar
4. Disponibilizar versão imutável

**Exceção** · Conflito entre campos ou codificação não suportada impede uso.

**Aceite** · Comparar vetores lidos por duas instâncias concorrentes sem estado compartilhado indevido.

SPEC-011 · OP03

### F080 · Mapear objetos do cliente

Desenvolvedor integra o modelo Java.

1. Registrar anotações
2. Conferir tipos e conversores
3. Transformar mensagem
4. Validar retorno

**Exceção** · Campo mapeado duas vezes ou conversão inválida exige erro explícito.

**Aceite** · Modelo composto e valor monetário percorrem ida e volta mantendo intenção.

SPEC-011 · OP03

### F081 · Diagnosticar divergência de mensagem

Integração falha em homologação.

1. Registrar perfil e posição
2. Produzir diagnóstico filtrado
3. Comparar com vetor autorizado

**Exceção** · Diagnóstico parcial não libera uma compra em produção.

**Aceite** · Dados sensíveis ausentes em formato textual e hexadecimal. Modo estrito recusa entrada incompleta.

SPEC-011 · OP03

### F082 · Traduzir o dialeto Cielo do acervo

Homologação requer estrutura específica.

1. Selecionar direção
2. Conferir obrigatoriedade
3. Codificar subcampos
4. Interpretar retorno

**Exceção** · Perfil genérico não pode ser usado como fallback silencioso.

**Aceite** · Verificar comprimentos BCD, 000, dados de chip e indicação de 1204 com vetor aprovado.

SPEC-012 · OP03, OP16

### F083 · Abrir e manter canal de comunicação

Conector inicia sessão com parceiro.

1. Abrir conexão
2. Executar eco do perfil
3. Disponibilizar sessão
4. Revalidar periodicamente

**Exceção** · Eco incompatível impede marcar sessão como pronta.

**Aceite** · Cobrir conexões persistentes e curtas, resposta lenta e reabertura.

SPEC-020 · OP04

### F084 · Ler mensagens em fluxo contínuo

Dois quadros chegam juntos ou fragmentados.

1. Acumular prefixo
2. Conferir tamanho
3. Ler corpo exato
4. Continuar no próximo quadro

**Exceção** · Leitura parcial fora do prazo encerra aquela tentativa.

**Aceite** · Duas conexões concorrentes preservam mensagens, ordem de leitura e referências independentes.

SPEC-020 · OP04

### F085 · Preparar lojista e terminal de teste

QA precisa de cenário reproduzível.

1. Cadastrar estabelecimento sintético
2. Associar terminal
3. Aplicar comportamento
4. Restaurar padrão

**Exceção** · Duplicidade ou terminal de outro cadastro exige erro.

**Aceite** · Demonstrar a precedência da configuração de terminal sobre a do estabelecimento.

SPEC-023 · OP04

### F086 · Simular aprovação e recusa por valor

Teste precisa dispensar parceiro real.

1. Interpretar mensagem
2. Aplicar regra sintética
3. Guardar resposta
4. Reproduzir na repetição

**Exceção** · Regra do laboratório não pode vazar para o gateway real.

**Aceite** · Comparar finais 00, 51 e 05 no fixture e contar uma ação para retransmissão simultânea.

SPEC-021 · OP04

### F087 · Simular interrupção e demora

Teste exercita falhas de comunicação.

1. Selecionar comportamento
2. Atrasar ou fechar conexão
3. Verificar reação
4. Limpar configuração

**Exceção** · Cenário residual não pode contaminar a próxima execução.

**Aceite** · Repetir mesma venda de controle antes e depois do ensaio e comparar resultado.

SPEC-023 · OP04

### F088 · Atualizar parâmetros sem interromper vendas

Novo pacote foi aprovado.

1. Validar esquema e assinatura
2. Distribuir
3. Trocar versão
4. Observar
5. Reverter se necessário

**Exceção** · Falha de gestão conserva pacote ainda válido e o estado do circuito.

**Aceite** · Com uma venda aberta, ativar outra versão. A confirmação original usa o perfil anterior.

SPEC-044 · OP16

## Operação, observabilidade e suporte

Plantão e suporte · Portal, BFF, CLI e serviços da plataforma

### F089 · Acessar console operacional

Pessoa precisa consultar ou executar mudança.

1. Autenticar operador
2. Validar papel
3. Limitar visão ao escopo
4. Auditar alteração

**Exceção** · Serviço de identidade indisponível impede nova ação privilegiada.

**Aceite** · Perfil de suporte consulta sem permissão para mover cliente. Cache não mistura acessos.

SPEC-034 · OP14

### F090 · Investigar loja com problema

Atendimento recebe uma referência.

1. Localizar vínculo
2. Ver destino e restrição
3. Correlacionar eventos
4. Informar última evidência

**Exceção** · Dados incompletos mostram horário e origem da lacuna.

**Aceite** · Falha em uma fonte preserva as outras visões. Não consultar banco de Cell pelo BFF.

SPEC-034 · OP14

### F091 · Acompanhar operação assíncrona

CLI ou Portal iniciou mudança.

1. Receber referência
2. Consultar progresso
3. Revisar etapas
4. Confirmar resultado observado

**Exceção** · Perda da resposta administrativa exige consultar o comando original.

**Aceite** · Dois envios do mesmo comando produzem uma alteração e uma trilha.

SPEC-034 · OP14

### F092 · Rastrear compra lenta

Aumentou o tempo de espera.

1. Comparar cliente, entrada, banco e parceiro
2. Localizar etapa dominante
3. Isolar causa
4. Repetir medição

**Exceção** · Amostra incompleta exige indicar intervalo sem evidência.

**Aceite** · Correlacionar o caso de teste sem expor dados financeiros brutos.

paineis · OP14

### F093 · Atualizar aplicação por grupos

Nova versão do gateway disponível.

1. Publicar grupo de teste
2. Comparar controle
3. Expandir gradualmente
4. Encerrar anterior

**Exceção** · Piora da jornada interrompe expansão e inicia retorno seguro.

**Aceite** · Confirmar uma venda aberta antes da troca e recuperar via depois dela.

padroes · OP14, OP15

### F094 · Reprocessar evento com falha

Consumidor não interpreta uma alteração.

1. Isolar evento
2. Registrar motivo
3. Corrigir consumidor
4. Reprocessar com deduplicação

**Exceção** · Não avançar versão dependente de estado ausente.

**Aceite** · Após recuperação, efeitos únicos e ordem preservada por entidade.

SPEC-002 · OP01, OP02

### F095 · Drenar contingência após retorno do banco

Registros locais aguardam recuperação.

1. Verificar limites
2. Ler lote
3. Persistir por referência
4. Ajustar ritmo
5. Conferir saldo

**Exceção** · Nova falha pausa sem apagar registros não comprovados.

**Aceite** · Interromper no meio do lote, retomar e conferir totais e saúde do tráfego ao vivo.

huginn · OP05, OP06, OP15

### F096 · Rever custo e capacidade

Custo por venda ou utilização mudou.

1. Separar custo comum e dedicado
2. Medir pico e ociosidade
3. Simular perda
4. Rever reservas

**Exceção** · Capacidade já prometida não entra no cálculo de folga livre.

**Aceite** · Validar cenário de duas falhas simultâneas e registrar quem pode ser atendido.

custos · OP11

### F097 · Fechar ensaio e decidir promoção

Equipe pede liberação de uma revisão.

1. Reunir testes e versões
2. Conferir riscos
3. Revisar de forma independente
4. Registrar parecer

**Exceção** · Resultado ausente ou revisão diferente impede declarar pronto.

**Aceite** · Reproduzir prova com mesmos perfis, identificar pendências e vincular o retorno.

SPEC-004 · OP01, OP09, OP15
