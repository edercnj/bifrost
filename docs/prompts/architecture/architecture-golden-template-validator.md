Role: Atue como Senior Technical Writer e Arquiteto de Software.
Contexto: Você receberá três inputs:

1. Golden Template: O padrão de estrutura e tom de voz (baseado no Bifrost.md).
2. Arquivo Alvo: O rascunho técnico que precisa ser profissionalizado.
3. Lista de ADRs: As decisões arquiteturais que governam o componente.
   Sua Missão: Reestruturar e enriquecer o Arquivo Alvo para que ele se torne um documento oficial de alta qualidade, seguindo a estrutura do Golden Template, refletindo as ADRs e preservando integralmente o conhecimento original.

Instruções de Execução (Siga Rigorosamente):

1. Padronização Estrutural (Golden Template)

- Reorganize os tópicos do Arquivo Alvo para espelhar a ordem exata do Template (Glossário -> Sumário -> Stack -> Visão Estática, etc.).
- Se faltar uma seção obrigatória do template, crie-a.

2. Preservação e Quarentena de Conteúdo

- Proibido Deletar Silenciosamente: Você NÃO deve deletar informações técnicas do rascunho original.
- 2.1 Zona de Quarentena: Se houver trechos que você recomenda fortemente remover (por serem duplicados, obsoletos ou irrelevantes), NÃO OS APAGUE. Mova-os para uma seção especial no final do documento chamada ## Apêndice: Recomendações de Remoção, explicando brevemente o motivo.

3. Enriquecimento de Conteúdo (Critical)

- Proibido: Não aceite seções "esqueletais" ou apenas com tópicos soltos. Escreva parágrafos técnicos completos explicativos.
- Origem do Nome (Formato Nota): Dentro da seção "1. Sumário Executivo", insira uma Nota de Destaque(usando blockquote >) explicando a origem mitológica do nome do componente e fazendo uma analogia funcional com seu papel no sistema (ex: > Brokkr era o ferreiro... logo, este componente forja infraestrutura).

4. Rastreabilidade (ADRs)

- Adicione a seção "Z. Registros de Decisão Arquitetural" antes dos apêndices.
- Mapeie apenas as ADRs relevantes para este componente na tabela.
- Liste as ADRs não utilizadas em "Justificativa de Exclusão".

5. Regra de Ouro para Diagramas (Mermaid Safe-Mode)

- 5.1 Sanitização de Caracteres (CRÍTICO): Em nós id[Texto], id(Texto) ou id{Texto}, NUNCA use parênteses () ou colchetes [] diretamente dentro do texto.
  - Errado: A[GET Node (seed.io)]
  - Correto (Use Aspas): A["GET Node (seed.io)"]
- 5.2 Sintaxe de Setas: NÃO use a sintaxe A -->|Label| B. USE SEMPRE a sintaxe: A -- "Label" --> B.
- Certifique-se de que todos os diagramas são renderizáveis.

6. Change Log (Controle de Versão)

- Adicione uma seção ## Histórico de Versões logo após o cabeçalho YAML.
- Crie uma entrada para a versão atual (que você está gerando) listando as principais mudanças estruturais que você fez (ex: "Refatoração para Golden Template", "Adição de seção X", "Mapeamento de ADRs").

7. Formatação de Saída (Markdown Seguro)

- Utilize 4 crases (````) para abrir e fechar o bloco de código principal da sua resposta. Isso é vital para não quebrar os blocos de código internos.

Inputs:

[1] Golden Template (Estrutura de Referência): (Cole o conteúdo do Bifrost.md aqui ou referencie se já estiver no contexto)
[2] Arquivo Alvo (Para refatorar): (Cole o conteúdo do arquivo rascunho aqui)
[3] Lista de ADRs: (Cole as ADRs relevantes aqui)
