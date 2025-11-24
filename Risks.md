# Risks

Abaixo apresento uma análise crítica de Pontos Únicos de Falha (SPOF), Fragilidades Arquiteturais e Lacunas de Segurança, baseada nos documentos fornecidos.

## 1. Pontos Únicos de Falha (SPOFs)

Embora a arquitetura Transacional (Data Plane) seja descentralizada, a arquitetura de Gestão e Bootstrapping (Control Plane) apresenta gargalos críticos.

### A. O Cluster "YugabyteDB Global" (SPOF Oculto)

- O documento do Sindri menciona que a eleição de líder e o travamento global dependem de uma tabela sindri_leader_lease no YugabyteDB Global. O Yggdrasil também usa este banco para armazenar a topologia e replicar metadados.
- **O Risco**: Se o cluster Global do YugabyteDB (responsável por metadados, não transações) ficar indisponível ou sofrer corrupção:
- O Sindri para de funcionar (Split-Brain ou incapacidade de eleger líder).
- O Heimdall Publisher não consegue ler a topologia atualizada para gerar novos JSONs.
- Novos Merchants não conseguem ser onboardados.
- **Mitigação**: Garantir que o YugabyteDB Global seja implantado em configuração Multi-Region (ex: 3 regiões) com fator de replicação 3 ou 5, aceitando latência maior na escrita de metadados em troca de sobrevivência a falha regional completa.

### B. Seed Nodes (Gargalo de Bootstrapping)

O Muninn SDK depende de uma lista hardcoded de "Seed Nodes" caso a CDN falhe.

- **O Risco**: Em um cenário de ataque DDoS massivo contra a CDN, todos os milhões de SDKs tentarão conectar simultaneamente nesses poucos Load Balancers regionais (Seed Nodes). Se a infraestrutura de Seed não for elasticamente escalável (o que é difícil se os IPs são fixos/hardcoded no binário), você terá um ataque de negação de serviço autoinfligido (Thundering Herd), impedindo o Cold Boot de qualquer aplicativo.
- **Mitigação**: Implementar Jitter (atraso aleatório) agressivo no SDK antes de tentar conectar aos Seeds e utilizar DNS Rotativo para os Seeds ao invés de IPs fixos, se possível.
C. A Chave Privada do Heimdall Publisher
Toda a segurança da borda depende da assinatura digital do JSON de topologia.
**O Risco**: O documento menciona que a chave fica no KMS e é usada pelo Publisher. Se o serviço de KMS ficar indisponível, nenhum mapa novo é assinado. Pior: se a chave vazar, um atacante pode redirecionar todo o tráfego global para um servidor malicioso ("Black Hole" ou "Man-in-the-Middle"), pois o SDK confia cegamente na assinatura.

## 2. Fragilidades Arquiteturais

Aqui focamos em decisões de design que, embora funcionem na teoria, podem quebrar sob estresse operacional.

### A. Complexidade da Reconciliação do "Stand-in Processing" (SiP)

O Huginn e o Yggdrasil descrevem o modo offline onde dados são gravados em disco (PVC).

- **Fragilidade**: O documento menciona "Blind Reversal" e consistência eventual. O cenário de pesadelo é o Split-Brain Lógico:
- A Célula A entra em SiP (Offline).
- O Cliente (SDK) timeout, muda para a Célula B (Online).
- O Cliente cancela a transação na Célula B.
- A Célula A processa a transação original (que estava no buffer) e a envia para a adquirente.
- **Resultado**: O cliente foi cobrado (na A) e estornado na B, mas se a adquirente processar ambas, você pode ter disputas de Chargeback complexas ou inconsistência de saldo no Ledger. O sistema depende excessivamente da capacidade de "merge" posterior.

### B. Overengineering no Kubernetes (Operator Pattern)

O Sindri e o Brokkr automatizam a criação de infraestrutura física e lógica.

- **Fragilidade**: Automatizar a criação de clusters Kubernetes (EKS/AKS) e bancos de dados físicos via código (Go) é extremamente complexo.
Falhas na API da Cloud (ex: AWS não entrega instâncias nessa AZ) podem fazer o Sindri entrar em loop de retentativa.
Upgrade do Cluster YugabyteDB via Operator enquanto há transações em voo (Drain Mode) é uma operação de altíssimo risco. Um bug no Brokkr pode destruir acidentalmente células saudáveis durante uma tentativa de Self-Healing.

### C. Dependência do Localhost (Sidecar Coupling)

O Huginn delega toda a inteligência de dados para o Sidecar via localhost.

- **Fragilidade**: Se o Sidecar falhar (CrashLoopBackOff) ou consumir muita memória (OOMKilled) devido ao tamanho do buffer SiP, o Pod inteiro do Huginn cai (pois são acoplados no mesmo Pod). Isso significa que um problema de dados mata a capacidade de computação, violando o princípio de isolamento de falhas. O buffer em memória (L1 Cache) competindo com a aplicação principal por RAM é perigoso.

## 3. Fragilidades de Segurança

### A. Confiança Cega no "Localhost"

O documento diz que a aplicação fala com o Sidecar via Loopback (texto plano ou gRPC simples).

- **Falha**: Em ambientes Kubernetes Zero-Trust, localhost não deve ser implicitamente confiável. Se um atacante conseguir RCE (Remote Code Execution) no container do Huginn (via uma lib vulnerável, por exemplo), ele pode enviar comandos diretos para o Sidecar:
- Ler o cache L1 (dados de outros clientes).
- Injetar eventos falsos no buffer do SiP (que serão gravados no banco depois).
- **Recomendação**: Implementar mTLS ou validação de Token JWT mesmo na comunicação localhost (Internal Service Token).

### B. Ataque de Hardware ao Svalinn/SDK

O Svalinn emite certificados baseados em CSR gerado no hardware.

- **Falha**: O modelo assume que o hardware (POS/Celular) é inviolável. Se um grupo criminoso fizer engenharia reversa no binário do Muninn SDK ou extrair a chave privada de um dispositivo Android com root (bypassando o Keystore/Secure Enclave), eles podem emular um dispositivo válido. O sistema confia na Assinatura do certificado, mas não tem como garantir (via software apenas) que quem segura a chave é o dispositivo original e não um emulador em uma farm de bots.
C. Opaque panToken (Segurança por Obscuridade no SDK)
O SDK transporta um panToken opaco que ele não consegue ler.
A Falha: Embora seguro teoricamente, se a chave de criptografia (DUKPT) no backend (HSM) for comprometida ou se o algoritmo de derivação for fraco, todo o histórico de transações capturado pode ser descriptografado. O documento não detalha a rotação da Base Derivation Key (BDK). Se a BDK vazar, todos os panTokens derivados são comprometidos.

## 4. Diagrama de Domínios de Falha

Visualizando onde o sistema quebra sob pressão:

```mermaid
graph TD
    subgraph Global_Risks [🔴 Risco Sistêmico SPOF]
        GlobalYB[("YugabyteDB Global<br/>(Metadata & Locks)")]
        Sindri[Sindri Controller]
        Pub[Heimdall Publisher]
        
        GlobalYB -- "Se cair" --> Sindri
        GlobalYB -- "Se cair" --> Pub
        Pub -- "Não assina" --> CDN_Update[Atualização de Topologia]
    end

    subgraph Operations_Risks [🟠 Risco Operacional]
        Brokkr[Brokkr Operator]
        K8sAPI[Cloud Provider API]
        
        Brokkr -- "Bug no Loop" --> DeleteCell[Deleção Acidental de Célula]
        K8sAPI -- "Rate Limit/Falha" --> Sindri
    end

    subgraph Edge_Risks [🟡 Risco de Borda]
        CDN[CDN Global]
        Seed[Seed Nodes Hardcoded]
        
        CDN -- "DDoS/Outage" --> Seed
        Seed -- "Thundering Herd" --> Collapse[Falha de Bootstrapping]
    end
    
    style Global_Risks fill:#ffebee,stroke:#c62828
    style Operations_Risks fill:#fff3e0,stroke:#ef6c00
    style Edge_Risks fill:#fffde7,stroke:#fbc02d
```

## 5. Fundamentos para Fortalecimento

Para elevar a maturidade desta arquitetura, recomendo as seguintes ações fundamentais:

Observabilidade Distribuída Obrigatória: Com a lógica de "Late Reversal" e "SiP", é impossível debugar problemas sem um Trace ID que persista através do armazenamento offline. Implementar OpenTelemetry que grave o Trace Context junto com o payload no disco (buffer).

Chaos Engineering (Teste do Brokkr): O Brokkr é um componente perigoso. É necessário rodar testes de caos contínuos em ambiente de staging, simulando falhas parciais do Kubernetes para garantir que o Brokkr não delete células saudáveis achando que estão doentes.

Rate Limiting no Sidecar (Proteção de Ingestão): O Sidecar deve ter um mecanismo de Backpressure. Se o buffer em disco encher ou a CPU subir, ele deve rejeitar novas conexões do Huginn imediatamente (Fail Fast) antes de travar o nó.

Rotação de Chaves Automatizada (Svalinn): A segurança depende da não-extração da chave. Diminuir o TTL dos certificados de dispositivos (ex: de 1 ano para 7 dias) obriga a rotação constante, diminuindo a janela de oportunidade de um dispositivo clonado.

---

## Solucoes

### Risco A: Cluster "YugabyteDB Global" (O Cérebro Central)

O Problema: Se o banco de metadados cai, o Sindri (provisionamento) e o Heimdall (descoberta) param.
Solução Primária: Multi-Region Stretched Cluster Expandir o cluster YugabyteDB Global para 3 regiões geográficas (ex: US-East, SA-East, EU-West) com Synchronous Replication e fator de replicação (RF) de 3 ou 5.
Prós: RPO (Recovery Point Objective) Zero. Se a região inteira dos EUA cair, a Europa assume automaticamente sem perda de dados e sem intervenção humana.
Contras: Aumenta a latência de escrita de metadados (devido ao RTT entre continentes). Custo elevado de infraestrutura (3x).

### Risco B: Seed Nodes (Gargalo de Bootstrapping)

O Problema: IPs fixos no SDK criam risco de Thundering Herd (DDoS autoinfligido).
Solução Primária: DOH (DNS over HTTPS) com Domain Fronting O SDK não traz IPs fixos, mas sim uma lista de provedores de DOH confiáveis (Google, Cloudflare, Quad9) para resolver seed.bifrost.io.
Prós: Impossível de bloquear via firewall simples (tráfego 443). Permite mudar os IPs dos Seeds dinamicamente alterando o registro DNS, sem atualizar o App.
Contras: Dependência de terceiros (Google/Cloudflare).

### Risco C: Chave Privada do Heimdall (Chave Mestra)

O Problema: Uma chave assina tudo. Se vazar, o tráfego global é sequestrado.
Solução Primária: Assinatura Regionalizada (Blast Radius Reduction) O SDK passa a confiar em chaves específicas por região ou shard, não numa chave global. O Heimdall usa a chave key-br-v1 para usuários do Brasil e key-eu-v1 para Europa.
Prós: Se a chave do Brasil vazar, apenas usuários do Brasil são afetados. Facilita a revogação granular.
Contras: Aumenta a complexidade de gestão de chaves no SDK (precisa saber qual chave pública usar para validar).

## 2. Mitigação das Fragilidades Arquiteturais

### Risco A: Complexidade do SiP e Split-Brain Lógico

O Problema: Transação aprovada offline (A) conflita com cancelamento online (B).
Solução Primária: "Inbox Pattern" com Reconciliação Semântica Quando a célula A volta online e drena o buffer, ela não insere direto no Ledger. Ela joga numa "Inbox" (Fila de Reconciliação). Um worker processa essa fila comparando com o estado atual.
Regra: "Se existe um Estorno (Void) na Célula B para este ID, ignore a Venda da Célula A (ou marque como 'Compensada Automaticamente')."
Prós: Garante consistência final correta. Elimina disputas financeiras.
Contras: Aumenta o tempo para o dado aparecer no extrato final. Maior complexidade de desenvolvimento do Worker.

### Risco B: Overengineering (O Operador "Louco")

O Problema: Brokkr deletando células saudáveis por erro de lógica ou leitura de métricas.
Solução Primária: "Zombie Mode" (Cordon instead of Delete) Alterar o Brokkr para nunca deletar recursos destrutivamente em produção. Ao invés de kubectl delete deployment, ele faz kubectl cordon (remove do tráfego) e escala para 0 réplicas, mas mantém o PVC (disco) e os metadados intactos por 24h.
Prós: Reversão instantânea em caso de falso positivo. Preserva evidências forenses.
Contras: Aumenta o custo de storage (discos parados) e "sujeira" no cluster precisando de limpeza posterior (Garbage Collection).

### Risco C: Acoplamento Sidecar/Localhost

O Problema: Sidecar derruba App (OOM) ou App ataca Sidecar (RCE).
Solução Primária: QoS Garantido e Limites de Memória Rígidos Configurar o Kubernetes com classes de QoS Guaranteed. Definir que o buffer do SiP no Sidecar tem tamanho fixo em RAM (ex: 50MB) e o resto vai direto para disco (mmap ou streaming). Se o disco encher, o Sidecar rejeita novas conexões (Backpressure) em vez de explodir a memória.
Prós: Estabilidade. Protege o processo principal do Huginn.
Contras: Requer tuning fino. Se o disco for lento, a latência aumenta drasticamente.

## 3. Mitigação das Fragilidades de Segurança

### Risco A: Confiança no Localhost

O Problema: Atacante no container Huginn acessa dados do Sidecar.
Solução Primária: Token de Serviço Interno (Short-Lived JWT) Ao iniciar o Pod, o Kubernetes monta um volume projetado com um Token JWT único para aquele Pod. O Huginn deve enviar esse token em cada request gRPC para o Sidecar (Authorization: Bearer {pod-token}). O Sidecar valida se o token pertence ao mesmo ServiceAccount.
Prós: Defesa em profundidade. Mesmo com RCE, o atacante precisa extrair o token da memória/disco para falar com o Sidecar.
Contras: Overhead de validação de token em chamadas locais (microssegundos, mas conta).

### Risco B: Hardware/SDK Attacks

O Problema: Emuladores e dispositivos "rootados" clonando identidades.
Solução Primária: Attestation Service (Play Integrity / App Attest) O Svalinn só assina/renova o certificado se o SDK enviar junto um token recente de "Attestation" do SO (Android/iOS), provando que o bootloader está bloqueado, não há root e o App é genuíno da loja.
Prós: Bloqueia 99% dos emuladores e farms de bots.
Contras: Dependência da Google/Apple. Falsos positivos em custom ROMs.
Alternativa Tática: Análise Comportamental (Velocity Checks) O Sidecar monitora metadados: "Este certificado está transacionando de IPs de países diferentes em < 1 hora?" ou "A telemetria do acelerômetro é humana?". Se suspeito, revoga o certificado.
Prós: Independente de vendor de SO. Detecta ataques em tempo real.
Contras: Reativa (o ataque já aconteceu). Pode gerar bloqueios indevidos.
