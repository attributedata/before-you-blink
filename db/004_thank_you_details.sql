-- The thank-you email now repeats what the person told us.
create or replace function public.blink_claim_thanks(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare c private.blink_enquiries;
begin
  perform pg_advisory_xact_lock(hashtext('blink-thanks'));
  select * into c from private.blink_enquiries where id = p_id and email is not null and thanked_at is null and thank_tries < 3 and consented_at > now() - interval '7 days';
  if not found then return null; end if;
  if exists (select 1 from private.blink_enquiries where email = c.email and thanked_at > now() - interval '1 day')
     or (select count(*) from private.blink_enquiries where thanked_at > now() - interval '1 day') >= 80 then return null; end if;
  update private.blink_enquiries set thanked_at = now(), thank_tries = thank_tries + 1, thank_error = null where id = p_id;
  return jsonb_build_object('name', c.name, 'email', c.email, 'topics', c.topics, 'note', c.note);
end $$;
