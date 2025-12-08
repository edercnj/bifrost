# ADR-BIFROST-22: Adoção de MinIO para Object Storage

## Status

Proposed

## Contexto

A plataforma Bifrost, seguindo o princípio "Everything on Kubernetes" ([ADR-BIFROST-07]), busca minimizar a dependência de serviços proprietários de nuvem (Vendor Lock-in) para garantir portabilidade total entre Cloud Providers e ambientes On-Premise.

Atualmente, o componente **Heimdall** utiliza **AWS S3** para armazenar e distribuir os mapas de topologia. Embora o S3 seja o padrão de mercado, seu uso direto cria um acoplamento forte com a AWS, dificultando o deploy da plataforma em outras nuvens (Azure, GCP) ou em infraestrutura própria (Bare Metal) sem refatoração ou uso de adaptadores complexos.

## Decisão

Decidimos adotar o **MinIO** como a solução padrão de **Object Storage** para a plataforma Bifrost.

O MinIO é uma solução de armazenamento de objetos de alta performance, compatível com a API do S3, Kubernetes-native e capaz de rodar em qualquer infraestrutura.

### Critérios de Seleção

1.  **Compatibilidade S3:** O MinIO oferece compatibilidade estrita com a API do S3, permitindo que as aplicações (como o Heimdall) continuem usando os mesmos SDKs (AWS SDK) mudando apenas o Endpoint URL.
2.  **Cloud Agnostic:** Roda dentro do Kubernetes (via Operator), garantindo que a camada de persistência de objetos seja idêntica na AWS, Azure, GCP ou On-Premise.
3.  **Performance:** Otimizado para instruções SIMD, oferecendo throughput capaz de saturar redes de 100Gbps, adequado para cargas de trabalho de IA e Analytics (Mimir).
4.  **Consistência:** Garante consistência estrita (read-after-write) imediata, superior ao modelo eventual de alguns providers.

## Consequências

### Positivas

- **Portabilidade Total:** A plataforma torna-se independente do provedor de nuvem para armazenamento de objetos.
- **Consistência de Ambiente:** O mesmo software roda em Dev (Local), Staging e Prod, eliminando diferenças de comportamento do S3.
- **Soberania de Dados:** Controle total sobre onde os dados residem fisicamente, facilitando conformidade com leis de residência de dados.

### Negativas

- **Overhead Operacional:** A equipe de plataforma (Sindri/Brokkr) passa a ser responsável por gerenciar a disponibilidade, atualização e escala do cluster MinIO, tarefas antes delegadas à AWS.
- **Custo de Storage:** Em nuvens públicas, usar discos gerenciados (EBS/PVs) para rodar MinIO pode ser mais caro por GB do que usar o S3 nativo.

## Referências

- [ADR-BIFROST-07: Everything on Kubernetes](./ADR-BIFROST-07.md)
- [MinIO Documentation](https://min.io/docs/minio/kubernetes/upstream/index.html)
