-- One short thank-you email per enquiry. Sending happens in supabase/functions/blink-enquiry.
alter table private.blink_enquiries
  add column thanked_at timestamptz,
  add column thank_tries int not null default 0,
  add column thank_error text;
update private.blink_enquiries set thanked_at = now() where name = 'Test from Claude';

-- At most one per address a day and 80 a day in all, so the form can't be used to flood anyone.
create function public.blink_claim_thanks(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare c private.blink_enquiries;
begin
  perform pg_advisory_xact_lock(hashtext('blink-thanks'));
  select * into c from private.blink_enquiries where id = p_id and email is not null and thanked_at is null and thank_tries < 3 and consented_at > now() - interval '7 days';
  if not found then return null; end if;
  if exists (select 1 from private.blink_enquiries where email = c.email and thanked_at > now() - interval '1 day')
     or (select count(*) from private.blink_enquiries where thanked_at > now() - interval '1 day') >= 80 then return null; end if;
  update private.blink_enquiries set thanked_at = now(), thank_tries = thank_tries + 1, thank_error = null where id = p_id;
  return jsonb_build_object('name', c.name, 'email', c.email);
end $$;
create function public.blink_release_thanks(p_id uuid, p_error text) returns void
language sql security definer set search_path = '' as $$
  update private.blink_enquiries set thanked_at = null, thank_error = left(p_error, 300) where id = p_id
$$;
revoke execute on function public.blink_claim_thanks(uuid), public.blink_release_thanks(uuid, text) from public, anon, authenticated;
grant execute on function public.blink_claim_thanks(uuid), public.blink_release_thanks(uuid, text) to service_role;

select cron.schedule('blink-alerts', '*/15 * * * *', $$select private.blink_ask(id) from private.blink_enquiries
  where ((alerted_at is null and alert_tries < 5) or (email is not null and thanked_at is null and thank_tries < 3))
  and consented_at between now() - interval '7 days' and now() - interval '2 minutes' limit 20$$);
