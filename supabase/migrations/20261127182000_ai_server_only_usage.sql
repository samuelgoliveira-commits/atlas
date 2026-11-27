-- AI usage is accounting/audit data. Browser clients must not be able to forge it.
-- The Edge Function writes through the service role after validating the user's JWT
-- and organization membership. Existing data and tables are preserved.
drop policy if exists ai_usage_logs_insert on public.ai_usage_logs;
drop policy if exists ai_usage_logs_update on public.ai_usage_logs;
create policy ai_usage_logs_insert on public.ai_usage_logs
  for insert to authenticated
  with check (false);
create policy ai_usage_logs_update on public.ai_usage_logs
  for update to authenticated
  using (false)
  with check (false);
