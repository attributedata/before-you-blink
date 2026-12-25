-- The dashboard also says how often a player hit each round, so missed rounds and the red button can be listed.
do $m$
declare d text := pg_get_functiondef('public.blink_dashboard(uuid)'::regprocedure); a text; b text;
begin
  a := 'own as (select k, '; b := 'own as (select k, count(*) as tries, count(*) filter (where v < 1000) as hits, ';
  if (length(d) - length(replace(d, a, ''))) / length(a) <> 1 then raise exception 'own not found'; end if;
  d := replace(d, a, b);
  a := '''me'', round(o.mid::numeric), '; b := '''me'', round(o.mid::numeric), ''tries'', o.tries, ''hits'', o.hits, ';
  if (length(d) - length(replace(d, a, ''))) / length(a) <> 1 then raise exception 'games not found'; end if;
  execute replace(d, a, b);
end $m$;
