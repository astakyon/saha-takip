-- Düzeltme (şema 67 üzerinde, 4 Aralık 2026): hassas_degerler() "column t.ekip_id does not exist" (400) veriyordu.
-- Sebep: sorumlu sütunu olan her tabloya kapsamda(t.owner, t.sorumlu, t.ekip_id) koşulu ekleniyordu; bayiler'de sorumlu var, ekip_id yok.
-- Düzeltme: kapsam koşulu yalnız hem sorumlu hem ekip_id sütunu olan tablolara eklenir. bayiler'in RLS kuralları kapsamda kullanmaz.
-- Supabase SQL Editor'de bir kez çalıştırılır; veri değiştirmez.
create or replace function public.hassas_degerler(p_tablo text, p_sonra timestamptz default null, p_idler uuid[] default null)
returns table(id uuid, deger jsonb) language plpgsql stable security definer set search_path = public as $f$
declare h jsonb := public.hassas_kolonlar() -> p_tablo; kosul text; secim text; herhangi text;
begin
  if h is null then return; end if;
  select string_agg(format('%L, case when public.hassas_acik(t.owner, %L) then to_jsonb(t.%I) end', k, g ->> 'grup', k), ', '),
         string_agg(distinct format('public.hassas_acik(t.owner, %L)', g ->> 'grup'), ' or ')
    into secim, herhangi from jsonb_array_elements(h) g, jsonb_array_elements_text(g -> 'kol') k;
  kosul := format('public.yetki(t.owner, %L, %L) and public.dis_uygun(t.owner, %L, t.id) and (%s)', p_tablo, 'oku', p_tablo, herhangi);
  -- Kapsam (sorumlu / ekip) yalnız iki sütunu da olan tablolarda; ör. bayiler'de sorumlu var, ekip_id yok ve RLS'i kapsamda kullanmaz
  if (select count(distinct c.column_name) from information_schema.columns c where c.table_schema = 'public' and c.table_name = p_tablo and c.column_name in ('sorumlu', 'ekip_id')) = 2 then
    kosul := kosul || ' and public.kapsamda(t.owner, t.sorumlu, t.ekip_id)'; end if;
  if p_sonra is not null and exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = p_tablo and c.column_name = 'updated_at') then
    kosul := kosul || format(' and t.updated_at > %L', p_sonra); end if;
  if p_idler is not null then kosul := kosul || format(' and t.id = any(%L::uuid[])', p_idler); end if;
  return query execute format('select t.id, jsonb_strip_nulls(jsonb_build_object(%s)) from public.%I t where %s', secim, p_tablo, kosul);
end $f$;
revoke all on function public.hassas_degerler(text, timestamptz, uuid[]) from public, anon;
grant execute on function public.hassas_degerler(text, timestamptz, uuid[]) to authenticated;
notify pgrst, 'reload schema';
