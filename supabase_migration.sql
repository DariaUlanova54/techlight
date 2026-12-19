-- Новые поля журнала: комментарий и стоимость запчастей.
-- Выполнить один раз: Supabase → SQL Editor → вставить → Run.
alter table records add column if not exists comment text not null default '';
alter table records add column if not exists parts_cost numeric not null default 0;

-- Чтобы работали «Редактировать» и «Удалить» оборудование, у вошедших пользователей
-- должны быть права UPDATE/DELETE. Если у таблиц включён RLS и таких политик ещё нет,
-- раскомментируйте строки ниже (при желании ограничьте их ролью admin).
-- create policy "equipment update" on equipment for update to authenticated using (true) with check (true);
-- create policy "equipment delete" on equipment for delete to authenticated using (true);
-- create policy "records delete"   on records   for delete to authenticated using (true);
-- create policy "documents delete" on documents for delete to authenticated using (true);
