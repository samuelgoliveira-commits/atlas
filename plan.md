# Fleetbase Logistics Platform — Plano técnico

## Escopo

Evoluir o Fleetbase modificado em uma plataforma SaaS de logística, preservando Fleet-Ops, organizações, usuários, contatos, locais, pedidos, entregas, motoristas, veículos, frotas, rotas, rastreamento, ocorrências, relatórios, auditoria, notificações, WebSockets e integrações existentes. Marketplace, Storefront, catálogo comercial, carrinho, checkout, vendedores e pagamentos de comércio eletrônico permanecem fora do produto.

## Diagnóstico inicial

- O projeto contém `api/` Laravel 12, `console/` Ember 5, `socket/`, CI/CD e submódulos de extensões.
- O pacote `packages/storefront` aparece como submódulo e há referências Storefront em CI, release, documentação, ERD e `console/app/extensions/ledger.js`.
- O projeto Supabase `Atlas` (`enszrhlssimcwqwcbxsg`) está `ACTIVE_HEALTHY`, sem tabelas ou migrations aplicadas; não há dados para migrar.
- O Vercel não possui equipe/projeto Git vinculado nesta conexão. Portanto, não será criado deploy ou projeto Vercel sem um repositório remoto/destino confirmado.
- O Laravel, sockets e workers persistentes não serão forçados para Vercel. O frontend pode ser publicado na Vercel quando houver repositório conectado; API, sockets e workers devem continuar em serviço compatível com processos persistentes.

## Arquitetura alvo

1. **Console Ember**: experiência operacional responsiva, português brasileiro e inglês, tema claro/escuro, componentes reutilizáveis, mapas, tabelas e dashboards. Comunicação por API; nenhuma chave privada no navegador.
2. **API Laravel**: reaproveitar os contratos e engines Fleetbase existentes, com validação de entrada, autorização no backend, respostas padronizadas, rate limiting, logs seguros e contexto de organização derivado da sessão.
3. **Supabase PostgreSQL/Auth/Storage**: esquema multi-tenant versionado, RLS em tabelas privadas, constraints, índices, auditoria e storage separado por organização. O `service_role` fica somente em processos de backend/worker.
4. **Tempo real e assíncrono**: manter `socket/`, filas e workers fora da Vercel quando forem persistentes. Eventos de tracking e notificações devem ser idempotentes.
5. **IA**: requests e consumo persistidos por organização, com execução server-side e limites por tenant; nunca expor credenciais de provedor no console.

## Fases de implementação

### Fase 1 — Fundação e segurança

- Criar schema PostgreSQL versionado para organizações, membros, papéis, permissões, empresas, contatos, endereços, locais, pedidos, entregas, rotas, frota, rastreamento, ocorrências, comentários, notificações, arquivos, relatórios, auditoria, API keys, webhooks, integrações e IA.
- Criar funções de contexto seguro da sessão e políticas RLS separadas para SELECT/INSERT/UPDATE/DELETE.
- Corrigir funções `SECURITY DEFINER` públicas sem necessidade de execução anônima.
- Gerar tipos TypeScript e registrar instruções para aplicar migrations.

### Fase 2 — Integração do produto existente

- Mapear modelos, rotas e permissões Fleet-Ops; conectar a camada de organização ao contexto Supabase/API.
- Preservar contratos logísticos existentes e adaptar somente os pontos incompatíveis.
- Adicionar testes de isolamento entre organizações, alterações de `organization_id`, acesso indireto e Storage.

### Fase 3 — Console operacional

- Refinar navegação e dashboards executivo/operacional.
- Consolidar estados de carregamento, vazios, erro/sucesso, busca global, filtros salvos, notificações e acessibilidade.
- Manter mapas e rastreamento em tempo real, com fallback claro quando o socket estiver indisponível.

### Fase 4 — Desativação Storefront

- Remover o submódulo `packages/storefront`, dependências, manifests de release/CI e rotas/referências Storefront.
- Separar referências legítimas a “marketplace de extensões” da funcionalidade comercial Storefront.
- Atualizar ERD e documentação sem apagar migrations históricas existentes; neste checkout não há migrations locais do Fleetbase para apagar.
- Validar que Fleet-Ops, Ledger operacional, Customer Portal e extensões logísticas continuam compilando.

### Fase 5 — Deploy e operação

- Conectar o console a um repositório remoto e só então criar/reutilizar projeto Vercel.
- Publicar frontend estático na Vercel; manter Laravel/socket/workers em runtime compatível e documentar endpoints.
- Configurar observabilidade, backups, rotação de chaves, limites de API e runbooks.

## Modelo de dados e segurança

Toda entidade de negócio terá `organization_id` direto ou relacionamento protegido por organização. A organização ativa virá de claim de sessão emitido pelo backend; `organization_id` enviado pelo cliente nunca será considerado suficiente. As políticas RLS usarão funções em schema privado e não usarão `USING (true)` para dados privados. Auditoria será append-only para usuários comuns, e API keys/webhooks terão escopo, estado e revogação.

## Design

### Estilos candidatos

- **Operations cockpit editorial** — 0,06: alta densidade informacional com tipografia editorial e acentos âmbar.
- **Carbon logistics control** — 0,07: dark-first, contraste alto e componentes técnicos.
- **Calm dispatch SaaS** — 0,05: superfícies claras, azul petróleo e estados operacionais legíveis.

**Escolha:** Calm dispatch SaaS.

- **Movimento:** SaaS operacional contemporâneo, inspirado em centrais de despacho e mapas náuticos.
- **Princípios:** clareza antes da decoração; hierarquia por estado; densidade ajustável; feedback imediato.
- **Cores:** azul petróleo como confiança e direção; ciano para atividade; âmbar para atenção; vermelho apenas para risco; superfícies neutras para longos turnos.
- **Layout:** barra lateral compacta, cabeçalhos contextuais e painéis assimétricos de métricas/mapa/lista, evitando uma grade central rígida.
- **Assinaturas:** linha de status com pontos de atividade; chips de SLA; mapa como superfície operacional, não como decoração.
- **Interação/animação:** transições curtas, foco visível, skeletons estruturais e atualizações de tracking sem saltos de layout.
- **Tipografia:** Inter para interface e IBM Plex Mono para IDs, placas, coordenadas e timestamps.
- **Essência:** “uma central de operações que transforma cada entrega em uma decisão visível”; confiável, direta, preparada.
- **Voz:** títulos objetivos e CTAs acionáveis. Exemplos: “A operação está sob controle.” / “Resolver ocorrência”.
- **Marca:** wordmark com uma seta segmentada atravessando um ponto de rota.
- **Cor proprietária:** azul petróleo `#0D3B4C`.

## Estrutura de projeto

- `console/`: aplicação Ember, rotas, componentes, extensões e traduções.
- `api/`: aplicação Laravel, autenticação, autorização, contratos REST, filas e workers.
- `socket/`: servidor de tempo real.
- `packages/fleetops*`: domínio logístico e dados Fleet-Ops.
- `supabase/migrations/`: migrations PostgreSQL da camada SaaS, independentes das migrations Laravel.
- `docs/`: modelo de dados, segurança, deploy, operação e compatibilidade.
- `tests/`: testes de contrato, RLS e integração.

## Critério de compatibilidade

Nenhuma remoção de tabela ou migration existente será feita sem confirmação explícita. Como o projeto Atlas está vazio, a fundação pode ser aplicada sem risco de apagar dados. A eliminação de Storefront no código será feita como mudança rastreável, com build e testes após cada conjunto de referências.
