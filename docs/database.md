# Banco de dados e segurança

O projeto usa o Supabase Atlas (`enszrhlssimcwqwcbxsg`) em `us-east-1`. A URL pública do projeto é `https://enszrhlssimcwqwcbxsg.supabase.co`. O frontend deve receber apenas a URL e a chave publishable/anon; `SUPABASE_SERVICE_ROLE_KEY` permanece exclusivamente no backend, workers e jobs administrativos.

## Migration aplicada

A migration `logistics_foundation` foi aplicada pelo MCP Supabase e registrada como versão `20261125203129`. Ela cria as entidades logísticas e de governança: organizações, membros, papéis, permissões, empresas, contatos, endereços, locais, frotas, motoristas, veículos, trailers, pedidos, itens logísticos, entregas, paradas, rotas, tracking, áreas, tarifas, ocorrências, comentários, notificações, arquivos, relatórios, auditoria, API keys, webhooks, integrações e requests/uso de IA.

A migration complementar `logistics_foreign_key_indexes` foi aplicada e registrada como `20261126193830`. Ela cobre as foreign keys usadas nos relacionamentos organizacionais e operacionais sem remover ou alterar dados da migration inicial.

Todas as tabelas privadas estão com RLS habilitado. As políticas estão separadas por SELECT, INSERT, UPDATE e DELETE. O contexto de organização usa o claim confiável `active_organization_id`; para o caso inicial, a função deriva a organização somente quando existe exatamente uma associação ativa, nunca a partir de um `organization_id` arbitrário enviado pelo cliente. O bootstrap autenticado usa apenas `public.create_organization`, um wrapper estreito que delega à implementação `SECURITY DEFINER` em `app`. Auditoria e uso de IA não podem ser excluídos por usuários comuns. A função legada pública `rls_auto_enable()` teve sua execução revogada para `public`, `anon` e `authenticated`.

## Tipos e migrations locais

Regenerar os tipos com o MCP Supabase ou com o fluxo equivalente do projeto após cada alteração de schema. O arquivo gerado é `supabase/types.ts`. Aplicações futuras devem usar `supabase/migrations/` e `apply_migration`; não use `execute_sql` para DDL. O timestamp local da migration inicial (`20261125203000`) não deve ser renomeado para a versão já registrada (`20261125203129`); a versão do Atlas é preservada no histórico e a migration complementar local acompanha sua versão registrada.

## Advisors

O advisor de segurança pós-migration retornou zero lints. Depois da migration complementar, o advisor de performance não aponta mais foreign keys sem índice; os avisos restantes são apenas índices ainda não utilizados, esperados em um banco recém-criado antes da carga operacional.

## Testes obrigatórios

As invariantes estáticas estão em `supabase/tests/rls_invariants.sql`; os cenários HTTP com dois JWTs estão descritos em `supabase/tests/rls_isolation_cases.md`. Antes de produção, cobrir com usuários de duas organizações: leitura cruzada, alteração de `organization_id`, UPDATE/DELETE cruzado, acesso sem sessão, acesso indireto por `orders -> deliveries -> stops`, Storage por prefixo da organização, API keys revogadas e auditoria append-only. O bootstrap autenticado usa o RPC estreito `public.create_organization`, sem abrir uma policy de inserção irrestrita e sem colocar service role no frontend.
