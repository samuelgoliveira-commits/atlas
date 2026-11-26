# Deploy e operação

## Vercel

A conexão Vercel atual não tem uma equipe autorizada nem projetos Git vinculados. Nenhum projeto ou deploy foi criado. Para publicar o console Ember na Vercel, primeiro conecte o repositório remoto correto e autorize a equipe no Vercel; depois configure o diretório `console/`, o Node 22 e o comando de build do Ember conforme o lockfile.

A documentação consultada da Vercel mostra suporte a funções serverless e alguns padrões de WebSocket, mas isso não substitui um runtime persistente para o Laravel Octane, filas, workers e o socket server atual. Por isso, o plano mantém `api/`, `socket/` e workers em um serviço separado compatível com processos persistentes, e usa a Vercel apenas para frontend e endpoints leves comprovadamente compatíveis.

## Variáveis

Nunca versionar chaves reais. O navegador recebe apenas valores públicos necessários, como a URL Supabase e publishable/anon key. `SUPABASE_SERVICE_ROLE_KEY`, segredos de webhook, hashes de API keys, credenciais de integrações e tokens de IA ficam no backend/worker.

## Ordem de publicação

Primeiro aplicar migrations e advisors no Supabase; depois configurar o serviço Laravel e validar health check, autenticação, contexto de organização e rate limiting; em seguida configurar socket/filas; por último conectar o repositório do console à Vercel. A publicação não deve incluir `packages/storefront`, referências de checkout ou chaves Storefront.
