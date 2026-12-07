-- NHS ERP : User management (run after 001). Idempotent.

-- Admin changes a user's role. Guards: admin only, never remove the last admin.
create or replace function public.set_user_role(p_user_id uuid, p_role text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Only admins can change roles'; end if;
  if p_role not in ('admin','staff') then raise exception 'Invalid role'; end if;
  if p_role = 'staff'
     and (select role from public.profiles where id = p_user_id) = 'admin'
     and (select count(*) from public.profiles where role = 'admin') <= 1 then
    raise exception 'Cannot remove the last admin';
  end if;
  update public.profiles set role = p_role where id = p_user_id;
  if not found then raise exception 'User not found'; end if;
end $$;

-- Admin renames a user.
create or replace function public.set_user_name(p_user_id uuid, p_name text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Only admins can edit users'; end if;
  if coalesce(trim(p_name),'') = '' then raise exception 'Name is required'; end if;
  update public.profiles set full_name = trim(p_name) where id = p_user_id;
end $$;

revoke all on function public.set_user_role(uuid,text) from public, anon;
revoke all on function public.set_user_name(uuid,text) from public, anon;
grant execute on function public.set_user_role(uuid,text) to authenticated;
grant execute on function public.set_user_name(uuid,text) to authenticated;

-- Close the direct-update path: role changes must go through the functions above.
drop policy if exists profiles_update_admin on public.profiles;
