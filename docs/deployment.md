# Deploy e operação

## Arquitetura publicada

O console Ember é publicado pela Netlify a partir do repositório GitHub `samuelgoliveira-commits/atlas`, com o diretório-base `console/`, Node 22, pnpm e build estático em `console/dist`. O site Netlify configurado para o projeto é `atlas-al20`. Pushes na branch `main` devem ser a origem dos deploys de produção; Deploy Previews podem ser usados para pull requests.

A Netlify hospeda o frontend e não deve receber credenciais administrativas, workers ou processos persistentes. O arquivo `netlify.toml` versionado contém apenas comandos e configuração pública de build; valores sensíveis devem ser cadastrados no ambiente Netlify, nunca no GitHub.

## Backend Supabase Atlas

O Supabase Atlas (`enszrhlssimcwqwcbxsg`, região `us-east-1`) é a camada principal de dados logísticos: PostgreSQL, RLS multi-tenant, autenticação e Storage conforme os módulos efetivamente habilitados. O console agora usa Auth/PostgREST diretamente quando `SUPABASE_ENABLED` está ativo, recebendo somente a URL pública e a chave publishable/anon. O bootstrap inicial usa o RPC autenticado `public.create_organization`, enquanto webhooks, jobs e IA privilegiados continuam em backend confiável com `SUPABASE_SERVICE_ROLE_KEY` fora do bundle frontend.

A migration `logistics_foundation`, a migration `logistics_foreign_key_indexes` e as migrations de compatibilidade com Supabase Auth/bootstrap já foram aplicadas no Atlas. Antes da produção, ainda é necessário executar os cenários HTTP com dois JWTs, validar autenticação e confirmar que cada chamada deriva o `organization_id` do contexto da sessão; o cliente nunca pode impor arbitrariamente a organização ativa.

## Componentes que não são serverless

O checkout comercial, marketplace e Storefront não fazem parte do produto. O Laravel Fleetbase existente, SocketCluster, filas e workers continuam no repositório para preservar compatibilidade e contratos logísticos legados; eles não são publicados como funções Netlify. Se esses componentes forem necessários durante a transição, devem rodar em serviços persistentes separados, com endpoints protegidos e apontando para a camada backend aprovada. A migração de cada contrato Laravel para Supabase deve ser feita de forma incremental, sem apagar tabelas ou migrations existentes.

## Variáveis

Nunca versionar chaves reais. Variáveis públicas permitidas no frontend são limitadas à configuração explicitamente necessária, por exemplo `SUPABASE_URL`/`PUBLIC_SUPABASE_URL` e `SUPABASE_PUBLISHABLE_KEY`/anon key, conforme o adaptador do console. `SUPABASE_SERVICE_ROLE_KEY`, segredos de webhook, hashes de API keys, credenciais de integrações e tokens de IA ficam exclusivamente em funções confiáveis, workers ou serviços backend. Não usar `SUPABASE_SERVICE_ROLE_KEY` em `netlify.toml`, no `console/` ou em qualquer bundle publicado.

## Ordem de publicação

1. Aplicar e verificar migrations, RLS e advisors no Supabase Atlas.
2. Configurar autenticação, contexto de organização, Storage, rate limiting e testes HTTP de isolamento.
3. Configurar o console para consumir somente os contratos Supabase/backend aprovados, sem quebrar as funcionalidades logísticas existentes.
4. Publicar o console pela Netlify usando a branch `main` e validar build, rotas SPA, headers e variáveis públicas.
5. Operar Laravel, sockets, filas e workers em runtime persistente separado até que cada contrato tenha sido migrado e validado no Supabase.
