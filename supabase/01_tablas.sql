-- =====================================================================
-- EsenciApp · TAREA N.º 3 · Parte 2
-- Crea las 7 tablas, las reglas de seguridad (RLS) y datos de prueba
-- FICTICIOS. Pegar completo en Supabase > SQL Editor > Run.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) PERFILES: un perfil por cada persona con cuenta (alumno o admin)
-- ---------------------------------------------------------------------
create table public.perfiles (
  id         uuid primary key references auth.users (id) on delete cascade,
  nombre     text not null default '',
  telefono   text,
  rol        text not null default 'alumno' check (rol in ('alumno', 'admin')),
  creado_en  timestamptz not null default now()
);

-- Función de ayuda: ¿la persona conectada es admin/profesor?
create or replace function public.es_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.perfiles
    where id = (select auth.uid()) and rol = 'admin'
  );
$$;

-- Cuando alguien crea una cuenta, se le crea su perfil automáticamente
create or replace function public.crear_perfil_nuevo()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.perfiles (id, nombre)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'nombre', ''));
  return new;
end;
$$;

create trigger al_crear_usuario
  after insert on auth.users
  for each row execute function public.crear_perfil_nuevo();

-- Desde la app, nadie puede cambiarse su propio rol (solo un admin puede).
-- Desde el SQL Editor de Supabase (sin usuario conectado) sí se puede.
create or replace function public.proteger_rol()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.rol is distinct from old.rol
     and (select auth.uid()) is not null
     and not public.es_admin() then
    raise exception 'Solo un admin puede cambiar el rol';
  end if;
  return new;
end;
$$;

create trigger proteger_rol_perfil
  before update on public.perfiles
  for each row execute function public.proteger_rol();

-- ---------------------------------------------------------------------
-- 2) HORARIOS: las clases de la semana
-- ---------------------------------------------------------------------
create table public.horarios (
  id           bigint generated always as identity primary key,
  dia_semana   smallint not null check (dia_semana between 1 and 7), -- 1 = lunes
  hora_inicio  time not null,
  hora_fin     time not null,
  disciplina   text not null,          -- ej. 'Jiu Jitsu', 'MMA'
  nivel        text not null default 'Todos',
  profesor     text,
  cupo         integer check (cupo > 0),
  activo       boolean not null default true
);

-- ---------------------------------------------------------------------
-- 3) CLASES DE PRUEBA: solicitudes de personas interesadas
-- ---------------------------------------------------------------------
create table public.clases_prueba (
  id          bigint generated always as identity primary key,
  nombre      text not null,
  email       text not null,
  telefono    text,
  horario_id  bigint not null references public.horarios (id),
  fecha       date not null,
  estado      text not null default 'pendiente'
              check (estado in ('pendiente', 'confirmada', 'cancelada')),
  creado_en   timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 4) PAGOS: estado de la mensualidad de cada alumno (solo consulta)
-- ---------------------------------------------------------------------
create table public.pagos (
  id          bigint generated always as identity primary key,
  alumno_id   uuid not null references public.perfiles (id) on delete cascade,
  mes         date not null,           -- primer día del mes, ej. 2026-12-01
  monto       integer not null check (monto >= 0),  -- en pesos chilenos
  estado      text not null default 'pendiente'
              check (estado in ('pagado', 'pendiente', 'atrasado')),
  fecha_pago  date,
  unique (alumno_id, mes)
);

-- ---------------------------------------------------------------------
-- 5) COMPETENCIAS próximas
-- ---------------------------------------------------------------------
create table public.competencias (
  id               bigint generated always as identity primary key,
  nombre           text not null,
  fecha            date not null,
  lugar            text,
  descripcion      text,
  url_inscripcion  text
);

-- ---------------------------------------------------------------------
-- 6) VIDEOS de técnicas básicas
-- ---------------------------------------------------------------------
create table public.videos (
  id             bigint generated always as identity primary key,
  titulo         text not null,
  descripcion    text,
  categoria      text,                 -- ej. 'Guardia', 'Derribos'
  nivel          text not null default 'Principiante',
  url_video      text,                 -- se completa al subir el video
  miniatura_url  text,
  creado_en      timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- 7) BÚSQUEDAS hechas con el buscador de IA (para mejorar la app)
-- ---------------------------------------------------------------------
create table public.busquedas (
  id          bigint generated always as identity primary key,
  usuario_id  uuid references public.perfiles (id) on delete set null,
  consulta    text not null,
  creado_en   timestamptz not null default now()
);

-- Índices para que las consultas frecuentes sean rápidas
create index on public.clases_prueba (horario_id);
create index on public.pagos (alumno_id);
create index on public.busquedas (usuario_id);

-- =====================================================================
-- SEGURIDAD (RLS): quién puede ver o cambiar cada tabla
-- =====================================================================
alter table public.perfiles      enable row level security;
alter table public.horarios      enable row level security;
alter table public.clases_prueba enable row level security;
alter table public.pagos         enable row level security;
alter table public.competencias  enable row level security;
alter table public.videos        enable row level security;
alter table public.busquedas     enable row level security;

-- Permisos base de la API (las reglas RLS de abajo deciden el detalle)
grant select on public.horarios, public.competencias, public.videos to anon, authenticated;
grant insert on public.clases_prueba to anon, authenticated;
grant select, update on public.perfiles to authenticated;
grant select, insert, update, delete on
  public.horarios, public.clases_prueba, public.pagos,
  public.competencias, public.videos to authenticated;
grant select on public.busquedas to authenticated;

-- PERFILES: cada uno ve y edita el suyo; el admin ve y edita todos
create policy "Ver mi perfil o admin ve todos" on public.perfiles
  for select to authenticated
  using (id = (select auth.uid()) or (select public.es_admin()));
create policy "Editar mi perfil o admin edita todos" on public.perfiles
  for update to authenticated
  using (id = (select auth.uid()) or (select public.es_admin()))
  with check (id = (select auth.uid()) or (select public.es_admin()));

-- HORARIOS, COMPETENCIAS, VIDEOS: todos pueden ver; solo el admin cambia
create policy "Todos ven horarios activos" on public.horarios
  for select to anon, authenticated
  using (activo or (select public.es_admin()));
create policy "Admin gestiona horarios" on public.horarios
  for all to authenticated
  using ((select public.es_admin())) with check ((select public.es_admin()));

create policy "Todos ven competencias" on public.competencias
  for select to anon, authenticated using (true);
create policy "Admin gestiona competencias" on public.competencias
  for all to authenticated
  using ((select public.es_admin())) with check ((select public.es_admin()));

create policy "Todos ven videos" on public.videos
  for select to anon, authenticated using (true);
create policy "Admin gestiona videos" on public.videos
  for all to authenticated
  using ((select public.es_admin())) with check ((select public.es_admin()));

-- CLASES DE PRUEBA: cualquiera puede pedir una; solo el admin las ve y gestiona
create policy "Cualquiera agenda una clase de prueba" on public.clases_prueba
  for insert to anon, authenticated
  with check (estado = 'pendiente');
create policy "Admin gestiona clases de prueba" on public.clases_prueba
  for all to authenticated
  using ((select public.es_admin())) with check ((select public.es_admin()));

-- PAGOS: el alumno ve solo los suyos; el admin ve y gestiona todos
create policy "Alumno ve sus pagos" on public.pagos
  for select to authenticated
  using (alumno_id = (select auth.uid()));
create policy "Admin gestiona pagos" on public.pagos
  for all to authenticated
  using ((select public.es_admin())) with check ((select public.es_admin()));

-- BÚSQUEDAS: las guarda el servidor de la app; solo el admin las lee
create policy "Admin ve búsquedas" on public.busquedas
  for select to authenticated
  using ((select public.es_admin()));

-- =====================================================================
-- DATOS DE PRUEBA (FICTICIOS)
-- =====================================================================
insert into public.horarios (dia_semana, hora_inicio, hora_fin, disciplina, nivel, profesor, cupo) values
  (1, '07:00', '08:00', 'Jiu Jitsu', 'Todos',        'Profesor Ficticio A', 20),
  (1, '19:00', '20:30', 'Jiu Jitsu', 'Principiante', 'Profesor Ficticio A', 20),
  (2, '19:00', '20:30', 'MMA',       'Todos',        'Profesor Ficticio B', 15),
  (3, '19:00', '20:30', 'Jiu Jitsu', 'Avanzado',     'Profesor Ficticio A', 20),
  (4, '19:00', '20:30', 'MMA',       'Todos',        'Profesor Ficticio B', 15),
  (5, '19:00', '20:30', 'Jiu Jitsu', 'Todos',        'Profesor Ficticio A', 20),
  (6, '11:00', '12:30', 'Open Mat',  'Todos',        null,                  30);

insert into public.competencias (nombre, fecha, lugar, descripcion) values
  ('Copa Ficticia de Verano',   '2027-01-23', 'Santiago',   'Torneo de prueba, categorías gi y no-gi.'),
  ('Open Ficticio Valparaíso',  '2027-03-13', 'Valparaíso', 'Torneo de prueba para todos los niveles.'),
  ('Campeonato Ficticio Sur',   '2027-05-08', 'Concepción', 'Torneo de prueba por equipos.');

insert into public.videos (titulo, descripcion, categoria, nivel) values
  ('Postura básica en guardia cerrada', 'Video de prueba: cómo mantener la postura.', 'Guardia',  'Principiante'),
  ('Escape de montada (upa)',           'Video de prueba: escape básico de la montada.', 'Escapes', 'Principiante'),
  ('Derribo de doble pierna',           'Video de prueba: entrada básica de derribo.',   'Derribos','Principiante');

insert into public.clases_prueba (nombre, email, telefono, horario_id, fecha) values
  ('Persona Ficticia Uno', 'prueba1@ejemplo.com', '+56 9 0000 0001', 2, '2026-12-21'),
  ('Persona Ficticia Dos', 'prueba2@ejemplo.com', '+56 9 0000 0002', 3, '2026-12-22');

-- Los PAGOS de prueba se agregan después, cuando existan alumnos con cuenta.

-- Para comprobar: debería mostrar 7 horarios, 3 competencias y 3 videos
select
  (select count(*) from public.horarios)     as horarios,
  (select count(*) from public.competencias) as competencias,
  (select count(*) from public.videos)       as videos;
