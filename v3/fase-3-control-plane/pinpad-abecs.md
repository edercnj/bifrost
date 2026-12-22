# Pinpad ABECS na venda com várias adquirentes

A filial 05 aceita a mesma aplicação de cartão em duas redes. Na compra A17, o caixa precisa saber **quais redes podem processar aquele cartão** antes de escolher uma delas. O AID identifica a aplicação do cartão. A rede escolhida determina quais parâmetros usar para continuar.

Este anexo da [SPEC-032](SPEC-032-vanir-cargas-emv-bin-mcc.md) define o fluxo proposto para PDV com TEF. As regras do dispositivo vêm do [manual ABECS 2.20 e atualizações](../referencias/tef-pinpad/README.md). O vínculo com a loja, as verificações e os critérios de bloqueio abaixo são decisões de projeto do Bifrost.

## Quem faz o quê

| Componente | Responsabilidade |
|---|---|
| Vanir | Recebe os parâmetros de cada parceiro, valida a origem, conserva o perfil original e publica o conjunto permitido para a integradora, o estabelecimento e a filial. |
| Muninn e integração TEF do PDV | Verificam o vínculo e o pacote. Um único controlador local abre a sessão, consulta o pinpad, carrega as tabelas e conduz a leitura. Se uma biblioteca já controla o dispositivo, usar a API dela e evitar comandos concorrentes na porta. |
| Pinpad | Armazena os registros, executa a seleção EMV, trata o chip e a aproximação e captura a senha quando solicitada. |
| Huginn | Confere vínculo, produto, versão e adquirente escolhida antes de enviar ao autorizador pelo dialeto contratado. Rejeita uma rota incompatível. |
| Caixa | Guarda a referência A17, conclui a venda no canal e pede a confirmação comercial. A integração web digitada continua independente do leitor. |

## O mesmo AID em duas redes

Exemplo fictício de uma carga unificada. Os números das redes são locais a essa configuração. Os limites são valores de teste em reais.

| Rede | Registro | Aplicação | AID | Limite de aproximação |
|---|---|---|---|---|
| 01 | 01 | 01 | A0000000031010 | R$ 500 |
| 02 | 07 | 01 | A0000000031010 | R$ 300 |

O Vanir mantém os dois registros. Na interface do pinpad, a identidade é a combinação de tipo de tabela (`TAB_ID`), rede (`TAB_ACQ`, de 01 a 99) e registro (`TAB_RECIDX`, de 01 a ZZ). O tipo 1 contém AIDs e parâmetros. O tipo 2 contém chaves públicas das autoridades certificadoras (CAPKs). O tipo 3 contém certificados de emissor revogados. A lista de revogados é específica da rede e difere da revogação de uma CAPK.

Se ambas forem candidatas, o pinpad usa temporariamente o menor limite de transação por aproximação, R$ 300, na seleção inicial. Outros campos seguem regras próprias, como a interseção das capacidades do terminal. A etapa seguinte usa os parâmetros originais da adquirente escolhida. Nunca gravar o resultado provisório sobre os perfis de origem (§6.9.5.2, pp. 279–281).

## Preparar as tabelas e conferir a carga

1. O Muninn valida a configuração da loja e a permissão para cada rede. O adaptador converte a versão do conjunto em um identificador estável de dez caracteres, sem truncar hashes. Alterar rede, parâmetros, revogações ou modo exige nova versão. Se o identificador conflitar com conteúdo distinto, rejeitar a publicação.
2. Abrir a sessão e consultar capacidades e versões via `GIX` e `PP_TABVERnn`. Se o conjunto ativo e o vínculo ainda forem válidos e coincidirem, dispensar a carga. Conferir capacidade antes de enviar. O mínimo de armazenamento é de 160 AIDs e 80 CAPKs no total. Para seleção, prever até 128 registros candidatos. Não descartar registros em silêncio (pp. 191 e 252).
3. Reservar o dispositivo entre vendas. Iniciar com `TLI` e a versão pretendida. Prosseguir apenas com `ST_OK` ou `ST_TABVERDIF`. Enviar todos os lotes por `TLR` respeitando o tamanho dos registros e mensagens. Exigir sucesso em cada lote. Enviar `TLE` só após o último lote validado. **TLE sem TLR apaga as tabelas do escopo** (pp. 111–115).
4. Consultar a versão novamente antes de liberar o dispositivo. Se a resposta de `TLE` se perder, reconectar e consultar antes de repetir a carga. Uma versão anterior só permite operar se continuar autorizada e válida. Bloquear o perfil em caso de dúvida, expiração ou revogação. Versionamento confirma a versão declarada, sem provar a aceitação individual de cada registro. Validar a composição antes do envio e ensaiar os perfis no equipamento.

| Modo (§4.2) | Carga e versão | Início da venda |
|---|---|---|
| Apartado | Uma rede por vez. Usar seu índice em `TLI_ACQIDX` e conferir sua versão. Preservar as demais redes. | Informar essa rede em `SPE_ACQREF` no GCX. |
| Unificado | Carregar todas as redes juntas com `TLI_ACQIDX=00` e uma versão comum. Os AIDs conservam os índices das respectivas redes. | Omitir `SPE_ACQREF` no GCX. Filtrar por produto ou por lista de registros autorizados quando necessário. |

Ao remover uma rede ou mudar de modo, reconciliar o conjunto completo e impedir o uso de registros residuais. O índice 00 na abertura da carga indica abrangência. Num registro de CAPK ele identifica a tabela compartilhada.

## Quando compartilhar uma CAPK

Consultar por RID e índice da chave dentro da rede. No modo unificado, o sistema pode mover cópias idênticas de duas ou mais redes para a tabela 00 e retirar as respectivas duplicatas do pacote. Comparar RID, índice, expoente, módulo, presença de checksum e checksum. Preservar no Vanir a origem, validade e situação de cada cópia. No modo apartado, manter só tabelas específicas (§4.1.2, pp. 166–168).

- **Contato, durante GOX.** Procurar primeiro na rede selecionada. Consultar a tabela 00 se a rede não tiver a chave (pp. 267–268).
- **Aproximação, durante GCX.** Com aglutinação, o dispositivo usa exclusivamente a tabela 00. Sem ela, usa as redes candidatas. A especificação deixa a resolução de chaves duplicadas nessa segunda situação a cargo do kernel (p. 261).

Antes de aglutinar, conferir se 00 cobre todas as chaves requeridas para aproximação e se cada chave é permitida para as redes que poderão usá-la. Se duas redes divergirem para o mesmo RID e índice, conservar ambas na origem. Quando houver ambiguidade no kernel, pré-selecionar uma rede em modo apartado ou impedir a ativação desse perfil. Nunca escolher pela ordem de importação. Usar os comandos ABECS para a carga aglutinada. Os comandos transacionais obsoletos não reconhecem essa tabela.

## Da leitura à confirmação

1. **GCX.** Identificar o cartão e selecionar a aplicação. Para o exemplo, `PP_AIDTABINFO` pode devolver `010101020701`. Cada grupo de seis caracteres informa rede, registro e tipo de aplicação. Validar tamanho, até 20 grupos, índices e vínculo com a versão carregada. O campo difere da lista de candidatos anterior à seleção.
2. **Escolha da rede.** Cruzar os registros devolvidos com o produto e as rotas autorizadas para A17. Se nenhuma rede for elegível, encerrar sem autorização. Se a política escolher 02, fixar a rede, o registro 07 e a versão na tentativa. Uma mudança de destino de infraestrutura não troca a adquirente.
3. **GOX.** Continuar com `SPE_ACQREF=02`. A rede precisa constar na resposta anterior. Só solicitar autorização online ao Huginn quando `PP_GOXRES` começar por 2. Tratar recusa e resultado offline conforme o perfil. O piloto não habilita aprovação offline por conta própria.
4. **FCX.** Após a resposta online, devolver ao pinpad o resultado e os dados do emissor previstos pelo perfil, inclusive na recusa. A aproximação pode exigir reapresentação. A finalização EMV é distinta da confirmação comercial do caixa. Se faltar resposta ou o leitor cair após autorização, consultar A17 e tratar a pendência ou o desfazimento conforme o contrato. Não iniciar outra cobrança.

Aplicar SU001 ao tratamento de mensagens e medição de tempo em aproximação. SU002 torna obsoleto o modo de aproximação que simula tarja. Não converter falha de leitura em digitação automática. Registrar apenas referência, perfil, versão, etapa e resultado técnico. Excluir PIN, bloco de PIN, trilhas, número do cartão e conteúdo bruto das mensagens dos registros de diagnóstico.

## Como provar a integração

| Ensaio | Resultado verificável |
|---|---|
| OP08 • Simular a compra A17 e desconectar o leitor depois da aprovação | Recuperar a mesma referência. Contar uma autorização e nenhuma confirmação automática pelo dispositivo. |
| OP10 • Importar as duas redes, inverter a ordem e trocar só o limite de 02 | Preservar o registro de 01. Repetir a carga sem mudanças conserva a versão. Retirar uma CAPK revogada também do pacote compartilhado. |
| OP12 • Interromper o segundo lote e perder a resposta final em ensaios separados | No primeiro caso não emitir TLE. No segundo consultar GIX antes de prosseguir. Recusar versão desconhecida. |
| OP12 • Exercitar contato e aproximação com CAPKs iguais, distintas e ausentes | Conferir a busca por interface, impedir aglutinação incompleta e rejeitar a rede 03 antes do envio financeiro. |

Executar primeiro com um simulador do dispositivo e um autorizador de teste separados. Depois registrar modelo, firmware, kernel, perfil da adquirente, versão carregada e evidência sanitizada no pinpad físico. A simulação sozinha não certifica o equipamento.
