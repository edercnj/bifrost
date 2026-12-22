# Jornadas do Bifrost

Regras de produto e proposta de aceitação · 15/12/2026

## J01 · Provisionar uma integradora e suas lojas

**Implantação** — Ponte quer habilitar a Aurora e sua filial 05. Há cadastro e produto solicitados.

1. Receber pedido e referência
2. Validar empresa e vínculos
3. Reservar destino apto
4. Publicar vínculo ativo

**Se falhar** — Se cadastro ou capacidade faltarem, manter pendente. Repetir a solicitação não cria outra loja.

**Regra** — Cada filial tem identidade própria e herda as restrições vigentes da integradora. Aprovação cadastral não prova disponibilidade.

**Estados** — novo → validando → alocando → ativo

**Participantes** — Vanir, Sindri, Brokkr e Heimdall

**Aceite** — Ativar uma segunda filial e repetir o comando. Conferir dois vínculos, um por filial, sem destino duplicado.

[OP09](OP09.md) · [OP10](OP10.md) · [OP11](OP11.md) · [OP12](OP12.md)

## J02 · Ativar um canal de venda

**Integrador** — A filial já tem destino. Um PDV e uma aplicação web precisam vender.

1. Identificar aplicação ou dispositivo
2. Validar vínculo e autorização
3. Entregar configuração válida
4. Consultar rota assinada

**Se falhar** — Código de ativação reaproveitado ou identidade vencida impede ativação. Atualização incompleta conserva o conjunto anterior válido.

**Regra** — O pinpad guarda as tabelas e conduz a leitura EMV. O caixa conclui a venda. A integração web não depende de equipamento físico. A identidade não autoriza outra loja.

**Estados** — vinculado → identificado → configurado → apto

**Participantes** — Svalinn, Vanir, Muninn e Heimdall

**Aceite** — Ativar o PDV e a aplicação web. Tentar trocar a filial no pedido e provar que não sai mensagem financeira.

[OP09](OP09.md) · [OP10](OP10.md) · [OP12](OP12.md)

## J03 · Pagar e concluir a compra

**Sistema da loja** — Há identidade, produto habilitado, rota válida e um pedido de R$ 100 identificado por A17.

1. Pedir autorização
2. Obter aprovação e dados da via
3. Concluir a etapa do canal
4. Enviar confirmação separada

**Se falhar** — Recusa encerra a tentativa sem confirmação. Se a resposta sumir, consultar. Se a conclusão local falhar, recuperar ou pedir desfazimento.

**Regra** — Duas requisições distintas. Não confundir entrega de mensagem, término no cliente e efetivação pelo parceiro.

**Estados** — iniciada → autorizada → conclusão informada → desfecho comprovado

**Participantes** — Muninn, Huginn, b8583 e adquirente

**Aceite** — Executar POS, TEF e web. Antes da conclusão, nenhuma confirmação pelo gateway. Depois, uma única ação de confirmação.

[OP01](OP01.md) · [OP05](OP05.md) · [OP06](OP06.md) · [OP08](OP08.md)

## J04 · Recuperar venda e comprovante

**Sistema integrado** — A resposta se perdeu. A17 foi salva antes do envio.

1. Consultar a mesma referência
2. Identificar a origem
3. Verificar resultado e via
4. Retomar ou devolver comprovante

**Se falhar** — Se houver prova de inexistência, informar que não ocorreu. Se não houver prova, manter em conferência. Pedido de desfazimento é último recurso.

**Regra** — Ausência no relatório ou na reserva não prova inexistência. Venda apenas autorizada requer retomada da etapa local.

**Estados** — incerta → em consulta → resultado conhecido ou pendência

**Participantes** — Huginn, adaptador do parceiro e cliente integrado

**Aceite** — Perder a resposta após efetivação, mudar de destino e obter a via de A17. Contar uma venda e nenhum desfazimento.

[OP01](OP01.md) · [OP07](OP07.md) · [OP08](OP08.md) · [OP12](OP12.md)

## J05 · Desfazer antes da conclusão

**Aplicação da loja** — A17 foi autorizada, mas a emissão fiscal falhou e a loja solicita desfazer.

1. Referenciar A17
2. Checar vínculo e estado
3. Reservar ação exclusiva
4. Enviar e conferir resultado

**Se falhar** — Se outra confirmação já começou, apurar o desfecho. Se confirmada, recusar desfazimento prévio e direcionar para devolução autorizada.

**Regra** — Desfazer não é devolver dinheiro depois da conclusão. O gateway não recebe informação sobre entrega do produto.

**Estados** — autorizada → desfazimento pendente → desfeita ou em conferência

**Participantes** — Huginn, conector e adquirente

**Aceite** — Executar confirmação concorrente e dois pedidos de desfazimento. Não admitir dois efeitos financeiros incompatíveis. Inspecionar fila residual.

[OP01](OP01.md) · [OP04](OP04.md) · [OP06](OP06.md) · [OP07](OP07.md)

## J06 · Desfazer como último recurso

**Integração de origem** — A consulta não recuperou o resultado e a integração envia pedido explícito.

1. Recuperar referências originais
2. Consultar novamente se possível
3. Verificar regra da adquirente
4. Acompanhar compensação elegível

**Se falhar** — Se a prova chega antes do envio, devolver o desfecho. Se já enviado, correlacionar os dois resultados e encaminhar divergência para suporte.

**Regra** — Não inventar uma segunda venda nem disparar um desfazimento por simples demora. Não reportar sucesso enquanto a compensação for incerta.

**Estados** — incerta → solicitação registrada → ação em curso → desfecho

**Participantes** — Huginn, reserva e suporte

**Aceite** — Perder a conexão, repetir o comando pela reserva e injetar aprovação tardia. Conferir no máximo uma compensação, resultado rastreável e nenhuma nova compra.

[OP01](OP01.md) · [OP04](OP04.md) · [OP07](OP07.md) · [OP12](OP12.md)

## J07 · Perder a confirmação

**Integrador e suporte** — O sistema da loja terminou a compra, mas a confirmação ou sua resposta se perdeu.

1. Consultar estado do comando
2. Retomar a mesma confirmação
3. Observar política de silêncio
4. Registrar prova do parceiro

**Se falhar** — Antes de repetir, verificar a janela. Fora dela ou sem política confirmada, apurar no parceiro em vez de reenviar às cegas.

**Regra** — Algumas adquirentes confirmam no silêncio. Outras desfazem ao final do período. A liquidação permanece externa.

**Estados** — finalização local → confirmação incerta → efetivada ou desfeita ou pendente

**Participantes** — Cliente, Huginn e conector

**Aceite** — Executar com dois perfis sintéticos e relógio controlado. Mesmo silêncio, dois resultados diferentes, nenhum segundo pedido de autorização.

[OP01](OP01.md) · [OP04](OP04.md) · [OP06](OP06.md) · [OP07](OP07.md)

## J08 · Devolver um valor após a venda

**Gerente autorizada** — A17 está confirmada. A filial mudou de destino. A loja pede devolução de R$ 40.

1. Localizar compra original
2. Verificar saldo devolvível
3. Reservar valor e chave
4. Processar devolução vinculada

**Se falhar** — Se o retorno se perder, manter o valor reservado até esclarecer. Negar pedidos que ultrapassem o saldo disponível.

**Regra** — Cada devolução tem identidade própria. A soma das devoluções e reservas não ultrapassa a venda confirmada.

**Estados** — confirmada → devolução pendente → saldo atualizado

**Participantes** — Huginn, índice de origem e adquirente

**Aceite** — Repetir os mesmos R$ 40 e tentar R$ 70 em paralelo após a reserva de R$ 40. Saldo final de R$ 60, uma única devolução efetiva.

[OP07](OP07.md) · [OP12](OP12.md) · [OP16](OP16.md)

## J09 · Conter uma filial ruidosa

**Operações** — Uma atualização na filial 05 dispara consultas demais. As demais filiais estão saudáveis.

1. Identificar vínculo e impacto
2. Conter consultas na entrada
3. Mover filial para Q1
4. Medir vendas e vizinhos

**Se falhar** — Se Q1 não estiver apta, conter a rajada na entrada e escalar capacidade. Não transbordar carga para a reserva saudável.

**Regra** — Preservar venda, confirmação e recuperação. A medida de filial cobre seus vínculos e não move a rede inteira.

**Estados** — normal → contenção → isolada com venda

**Participantes** — Vanir, Brokkr, Heimdall, Muninn e Huginn

**Aceite** — Gerar rajada só na filial 05. Provar venda nela em Q1 e estabilidade da filial 06 e da Ipê nos destinos originais.

[OP11](OP11.md) · [OP12](OP12.md) · [OP13](OP13.md)

## J10 · Isolar uma integradora inteira

**Operações** — Uma falha na versão da Ponte atinge as 300 lojas integradas.

1. Confirmar origem comum
2. Aplicar regra à integradora
3. Mover vínculos por grupos
4. Conferir cobertura integral

**Se falhar** — Um cliente sem mapa novo continua limitado na entrada. Quarentena cheia não recebe tráfego acima da capacidade nem contamina o ambiente saudável.

**Regra** — Novas filiais herdam a restrição. Clientes de outras integradoras continuam em seus destinos, salvo restrição independente.

**Estados** — normal → migração por grupo → isolada

**Participantes** — Vanir, Sindri, Brokkr, Heimdall e Huginn

**Aceite** — Simular 300 vínculos, adicionar o 301º durante o corte e confirmar cobertura. Repetir com quatro integrações ruidosas e uma saudável.

[OP11](OP11.md) · [OP12](OP12.md) · [OP13](OP13.md)

## J11 · Bloquear e isolar por fraude

**Equipe de risco** — A autoridade de risco determinou bloqueio da integradora ou da filial.

1. Registrar alvo e motivo
2. Bloquear novas vendas
3. Isolar tráfego remanescente
4. Verificar todos os destinos

**Se falhar** — Se uma região não confirmar, manter alerta e restrição até comprovação. Vencimento de revisão não libera automaticamente.

**Regra** — Bloqueio vence preferência e contenção. Manter investigação em canal controlado. A reserva não pode ser caminho para nova cobrança.

**Estados** — ativo → bloqueio em propagação → bloqueado e isolado

**Participantes** — Risco, Vanir, Svalinn e Huginn

**Aceite** — Com mapa antigo e pela reserva, medir tempo até recusa efetiva e comprovar zero envios após bloqueio. Tentar liberar só a regra de volume.

[OP09](OP09.md) · [OP12](OP12.md) · [OP13](OP13.md)

## J12 · Sair da quarentena

**Operações e risco** — A causa foi corrigida, existe evidência de estabilidade e o escopo está identificado.

1. Revisar restrições restantes
2. Preparar retorno parcial
3. Publicar versão superior
4. Comparar com controle

**Se falhar** — Se voltar a saturar, pausar a expansão e manter os demais isolados. Se ainda houver bloqueio, não reabrir vendas.

**Regra** — Remover uma restrição não elimina as demais. Não reutilizar mapa vencido. Risco exige liberação explícita.

**Estados** — isolada → observação → retorno gradual → normal

**Participantes** — Vanir, Heimdall e operações

**Aceite** — Retirar a restrição da integradora com uma filial ainda bloqueada. Só a filial permanece impedida. Reproduzir recaída no primeiro grupo.

[OP13](OP13.md) · [OP14](OP14.md)

## J13 · Realocar cliente estratégico

**Plataforma** — A Aurora precisa de capacidade dedicada ou outra infraestrutura. Há vendas abertas.

1. Reservar e preparar destino
2. Fechar escrita antiga
3. Conferir índice e transferir dono
4. Publicar novo destino

**Se falhar** — Sem prova de exclusividade, interromper o corte. Depois da promoção, retorno exige nova geração e reconciliação.

**Regra** — Preservar consultas, confirmações e devoluções na origem correta. Diferenciar moradia permanente de destino temporário.

**Estados** — preparo → corte → nova geração → observação

**Participantes** — Vanir, Sindri, Brokkr, Heimdall e Huginn

**Aceite** — A17 anterior segue consultável e aceita ação compatível. A18 nova nasce no destino. A origem rejeita nova escrita com mapa antigo.

[OP11](OP11.md) · [OP12](OP12.md) · [OP14](OP14.md)

## J14 · Evacuar e reocupar um Stamp

**Plantão de infraestrutura** — Há indisponibilidade regional comprovada, reserva apta e aprovações exigidas.

1. Declarar indisponibilidade
2. Promover reservas aptas
3. Medir tráfego efetivo
4. Restaurar depois da estabilização

**Se falhar** — Se o monitor ou a capacidade forem inconclusivos, bloquear avanço automático e chamar o responsável.

**Regra** — Preservar a residência cadastrada. Não abandonar as vendas já feitas na reserva. Separar detecção e tempo após comando.

**Estados** — saudável → drenagem → reserva → retorno

**Participantes** — Sindri, Vanir, Heimdall, Muninn e Huginn

**Aceite** — Somar volume por destino, conferir residência intacta e comprovar ausência de cobrança dupla durante uma partição.

[OP12](OP12.md) · [OP14](OP14.md) · [OP15](OP15.md)

## J15 · Recuperar após falha de registro

**Plantão de dados** — O banco ou o canal de eventos parou. A equipe distingue qual recurso falhou.

1. Identificar última gravação
2. Aplicar política da falha
3. Retomar em lotes
4. Conciliar por referência

**Se falhar** — Se não existir meio durável válido, suspender novas autorizações nessa Cell. Relatório indisponível não cancela a compra.

**Regra** — Separar indisponibilidade de publicação de falta de persistência. Não assumir aprovação financeira pelo parceiro.

**Estados** — saudável → degradado → drenagem → reconciliado

**Participantes** — Huginn, PostgreSQL, Kafka e relatórios

**Aceite** — Derrubar o processo entre gravação e publicação e repetir na volta. Conferir um efeito por evento e atraso visível no painel.

[OP05](OP05.md) · [OP15](OP15.md)

## J16 · Habilitar uma adquirente

**Engenharia de integração** — Há contrato por produto e ambiente e material de homologação autorizado.

1. Versionar o perfil
2. Conferir vetores independentes
3. Executar ciclo e falhas
4. Liberar grupo de teste

**Se falhar** — Rejeitar habilitação de função sem prova. Conservar perfis antigos para vendas abertas.

**Regra** — Versão da norma, dialeto e política de ausência são dimensões independentes. Não escolher pelo nome comercial.

**Estados** — rascunho → teste → homologação → habilitação limitada

**Participantes** — Vanir, Huginn, b8583 e simulador

**Aceite** — Mesmo pedido semântico em dois perfis muda bytes e mantém a intenção. Reverter versão sem alterar ação sobre venda antiga.

[OP03](OP03.md) · [OP04](OP04.md) · [OP16](OP16.md)

## J17 · Reservar e capturar

**Integração de hotel** — A loja precisa reservar limite e só depois conhecer o valor final.

1. Solicitar pré-autorização
2. Guardar referência e validade
3. Capturar dentro do limite
4. Concluir e confirmar

**Se falhar** — Reserva expirada, excedida ou já capturada impede captura nova. Acompanhar liberação conforme o contrato.

**Regra** — Uma captura parcial não autoriza outra captura no recorte da SPEC-041. Capturar e confirmar são atos distintos.

**Estados** — pré-autorizada → capturada → confirmada

**Participantes** — Huginn, Vanir, Muninn e adquirente

**Aceite** — Disputar duas capturas da mesma reserva e testar fronteira de expiração. Provar um único efeito no parceiro.

[OP16](OP16.md) · [OP17](OP17.md)
