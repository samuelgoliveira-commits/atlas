# TODO — Fleetbase Logistics Platform

## Fundação Supabase e isolamento multi-tenant

- [x] Criar a migration inicial registrada como `20261125203129_logistics_foundation` para `organizations`, `organization_members`, `roles`, `permissions`, `role_permissions`, `user_roles`, `companies`, `contacts`, `addresses`, `places`, `orders`, `order_items`, `deliveries`, `delivery_stops`, `drivers`, `vehicles`, `fleets`, `trailers`, `routes`, `route_stops`, `tracking_events`, `service_areas`, `service_rates`, `issues`, `comments`, `notifications`, `files`, `reports`, `audit_logs`, `api_keys`, `webhooks`, `integration_settings`, `ai_requests` e `ai_usage_logs`.
- [x] Ativar RLS em todas as tabelas privadas, com políticas separadas para SELECT, INSERT, UPDATE e DELETE; auditoria e uso de IA não podem ser excluídos por usuários comuns; arquivos, API keys, webhooks e IA possuem organização e escopo.
- [x] Determinar a organização ativa pela sessão autenticada usando `active_organization_id` e não confiar no `organization_id` enviado pelo cliente.
- [x] Revogar a execução pública da função legada `public.rls_auto_enable()` e executar advisors de segurança após a migration.
- [x] Adicionar índices para as foreign keys indicadas pelo advisor de performance; o advisor não aponta mais foreign keys sem índice. Os testes de isolamento entre organizações permanecem como cenários HTTP pendentes em `supabase/tests/rls_isolation_cases.md`.

## API e autenticação

- [ ] Preservar Laravel quando compatível, validar dados recebidos, padronizar respostas com `data`, `error` e `meta.request_id`, aplicar autorização no backend, rate limiting e logs seguros.
- [ ] Implementar ou validar login, logout, recuperação de senha, confirmação de e-mail, sessão persistente/expiração/renovação, MFA quando disponível, convites, desativação, troca de senha e revogação de sessões.
- [ ] Gerar testes de API e RLS para isolamento entre organizações, administrador, usuário comum, sessão ausente, alteração de IDs, relacionamentos, Storage e API keys.

## Console logístico

- [ ] Preservar e integrar organizações, usuários, grupos, papéis, permissões, empresas, contatos, endereços, locais, pedidos, entregas, motoristas, veículos, frotas, trailers, tracking, rotas, áreas de serviço, tarifas, ocorrências, relatórios, arquivos, notificações, comentários, atividades, auditoria, WebSockets, extensões logísticas e integrações.
- [ ] Entregar dashboard executivo, dashboard operacional, mapa, métricas, tabelas avançadas, filtros salvos, busca global, notificações, estados vazios, skeletons, feedback, responsividade, acessibilidade, tema claro/escuro e português brasileiro/inglês.
- [ ] Manter componentes consistentes, navegação simples, monitoramento em tempo real e fallback operacional quando socket ou integrações estiverem indisponíveis.

## Remoção de comércio eletrônico

- [ ] Não criar nem reativar marketplace, Storefront, lojas, vendedores, produtos comerciais, catálogo, carrinho, checkout, promoções, cupons, pagamentos de marketplace, redes de lojas, e-commerce, storefront de cliente, chaves Storefront ou tokens de checkout.
- [ ] Remover ou marcar como incompatíveis referências antigas em submódulos, dependências, CI, release, documentação, ERD, configurações e registros do console, sem remover funcionalidades logísticas ou auditoria histórica sem justificativa.

## Deploy e operação

- [x] Documentar a separação entre frontend Netlify, backend Supabase Atlas e os componentes Laravel/socket/workers persistentes que permanecem fora da Netlify durante a migração.
- [ ] Confirmar o vínculo Git contínuo do site Netlify `atlas-al20` ao repositório `samuelgoliveira-commits/atlas`, executar o primeiro build de produção e configurar variáveis apenas por ambiente, sem credenciais reais no código.
- [ ] Documentar migrations, geração de tipos TypeScript, seeds de desenvolvimento, limpeza somente em desenvolvimento, backups, observabilidade, rotação de chaves e runbooks.
