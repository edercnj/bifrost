# ADR 001: Seleção de Runtime para o Orquestrador de Pagamentos (Huginn)Status: Aceito

Data: 22 de Novembro de 2025

Decisores: Arquitetura de Soluções, Engenharia de Plataforma

Contexto Técnico: [Bifrost V3 / Huginn Compute Unit]

Contexto
O componente huginn-payment-orchestrator é a unidade central de processamento da célula de execução. Sua função é receber transações, recuperar contexto via Sidecar, validar regras de negócio leves e encaminhar solicitações para conectores externos (Adquirentes).

As características da carga de trabalho (workload) identificadas são:

I/O Bound (Limitado por E/S): Aproximadamente 95% do tempo de processamento é gasto em espera de rede (aguardando respostas do Sidecar, Banco de Dados ou Adquirentes).

Alta Concorrência: O sistema deve suportar milhares de conexões simultâneas abertas aguardando resposta (estado idle).

Latência Crítica: O SLA de autorização é < 200ms.

Elasticidade Agressiva: Necessidade de Cold Start rápido para escalar horizontalmente (HPA) durante picos de tráfego.

A stack padrão corporativa tradicional (Java/Spring Boot), baseada no modelo Thread-per-Request, apresenta desafios significativos para este cenário específico, notadamente o alto consumo de memória por thread bloqueada e tempos de inicialização (startup) lentos na JVM, o que prejudica a densidade de pods no Kubernetes.

Decisão
Decidimos adotar Node.js (com TypeScript) como a tecnologia primária para o desenvolvimento do huginn-payment-orchestrator.

Como alternativa aprovada para cenários de extrema necessidade de performance de CPU, define-se o uso de Go (Golang).

Rejeitamos o uso de stacks baseadas em JVM (Java/Kotlin com Spring Boot) especificamente para este microsserviço, mantendo-as apenas para componentes legados ou serviços de conectividade que exijam bibliotecas específicas do ecossistema Java.

Justificativa
A escolha baseia-se nos seguintes fatores técnicos:

Modelo de Concorrência (Event Loop): O Node.js utiliza um modelo Single-Threaded Non-Blocking I/O. Isso permite que uma instância com pouca memória (ex: 512MB) gerencie milhares de conexões simultâneas sem o overhead de alocação de stack de memória por thread, típico de servidores de aplicação Java bloqueantes.

Eficiência com JSON: A comunicação com o SDK e o Frontend é inteiramente baseada em JSON. O Node.js (via V8 Engine) realiza o parsing e serialização de JSON nativamente, sem o custo de reflexão (Reflection) exigido por bibliotecas como Jackson/Gson em Java.

Velocidade de Inicialização (Cold Start): Aplicações Node.js e Go inicializam e estão prontas para receber tráfego em menos de 2 segundos. Aplicações Spring Boot típicas levam de 15 a 40 segundos para o warmup da JVM, o que atrasa a reação do Auto-scaler em eventos de pico.

Delegação de Complexidade: Tarefas pesadas de CPU (Criptografia, Hashing, Protocolos de Banco) foram movidas arquiteturalmente para o Yggdrasil Sidecar (escrito em Rust). O Orquestrador atua apenas como "cola lógica", cenário ideal para Node.js.

Comparativo de Benefícios

Critério Node.js / Go (Escolhido) Java / Spring Boot (Rejeitado) Impacto no Negócio
Modelo de I/O Assíncrono (Non-Blocking) Síncrono (Blocking)*Maior throughput por dólar investido.
Uso de RAM (Idle) Baixo (~30-50MB) Alto (~300-500MB) Redução drástica de custos de Cloud.
Boot Time < 2 segundos 15 - 40 segundos Resiliência e elasticidade em picos.
Overhead JSON Nulo (Nativo) Médio (Reflexão) Menor latência na borda.
*Nota: Soluções reativas em Java (WebFlux) existem, mas adicionam complexidade cognitiva desproporcional comparada à natureza nativa do Node.js para este fim.

Consequências
Como resultado desta decisão, teremos os seguintes impactos:

Positivas

Alta Densidade: Capacidade de rodar mais réplicas do orquestrador utilizando menos recursos de hardware no cluster Kubernetes.

Agilidade: Ciclos de desenvolvimento e deploy mais rápidos devido ao tamanho reduzido das imagens de container e tempo de build.

Alinhamento de Stack: Uso de TypeScript permite compartilhamento de tipos e contratos (DTOs) entre o Backend e o SDK/Frontend.

Negativas / Riscos

Segurança de Tipos: JavaScript é fracamente tipado.

Mitigação: É mandatório o uso de TypeScript em modo estrito (strict: true) no pipeline de CI/CD.

Limitação de CPU: O Event Loop pode ser bloqueado por cálculos matemáticos pesados.

Mitigação: Monitoramento de métricas de Event Loop Lag. Cálculos pesados devem ser delegados ao Sidecar ou implementados em Go.

Fragmentação de Conhecimento: Introdução de uma nova linguagem em um time possivelmente focado em Java.

Mitigação: Curva de aprendizado do Node.js é baixa. Criação de scaffolding e bibliotecas base para padronizar o desenvolvimento.

Referências
Designing Data-Intensive Applications (Martin Kleppmann) - Cap. 4: Encodings and Evolution.

Release It! (Michael Nygard) - Padrões de estabilidade e performance.
