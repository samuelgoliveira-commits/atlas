# Casos de isolamento RLS

Execute estes casos contra um banco de staging com dois usuários autenticados, cada um membro ativo de uma organização diferente. O claim `active_organization_id` deve ser emitido pelo backend de autenticação; o cliente não pode escolher uma organização da qual não seja membro.

1. Usuário A lista pedidos, entregas, paradas, tracking, arquivos e notificações: somente registros da organização A devem aparecer.
2. Usuário A tenta ler por ID um registro criado pela organização B: a resposta deve ser vazia ou `404`, sem revelar existência.
3. Usuário A tenta inserir ou atualizar qualquer registro com `organization_id` da organização B: a operação deve ser negada pelo `WITH CHECK`.
4. Usuário A tenta alterar o próprio registro de A para a organização B: a operação deve ser negada.
5. Sem sessão autenticada, SELECT/INSERT/UPDATE/DELETE nas tabelas privadas não deve retornar nem modificar dados.
6. Acesso indireto `orders -> deliveries -> delivery_stops -> route_stops` deve permanecer limitado à organização ativa.
7. Arquivos devem aceitar somente o prefixo lógico da organização ativa; a API deve validar bucket/path antes do Storage.
8. API key revogada ou expirada não pode autenticar requests nem ignorar o escopo organizacional.
9. Usuário comum não pode excluir `audit_logs` nem `ai_usage_logs`; escrita de auditoria deve ser feita por backend confiável.
10. Administrador da organização A pode administrar papéis e membros de A, mas não pode administrar registros da organização B.

A verificação estática de metadata pode ser executada com `psql -f supabase/tests/rls_invariants.sql`. Os casos acima exigem testes HTTP com dois JWTs e devem ser executados antes do primeiro deploy de produção.
