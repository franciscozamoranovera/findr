-- ============================================================================
-- findr · Actualización RedSalud Quilicura (fuente: redsalud.cl, 29-nov-2026)
-- No elimina nada. Solo inserta centros, médicos y vínculos que no existan.
-- Todo corre en una transacción: si algo falla, no queda nada a medias.
-- Ejecutar en Supabase → SQL Editor.
-- ============================================================================

-- 0) PRE-CHEQUEO (opcional, corre esto solo primero si quieres ver los defaults)
-- select column_name, column_default, is_identity, identity_generation, is_nullable
-- from information_schema.columns
-- where table_schema = 'public'
--   and table_name in ('healthcare_center','doctor_profile','doctor_healthcare_center')
-- order by table_name, ordinal_position;

begin;

-- ----------------------------------------------------------------------------
-- 1) CENTROS NUEVOS (solo si no existen por nombre)
--    healthcare_center_id se calcula como max+1 por si la columna no tiene default.
--    Comuna NULL = no la confirmé; complétala si la sabes.
-- ----------------------------------------------------------------------------
with nuevos(nombre, tipo, comuna, region) as (
  values
    ('Centro Médico y Dental RedSalud Conchalí', 'Centro Médico', 'Conchalí',       'Región Metropolitana'),
    ('IntegraMédica Manquehue',                  'Centro Médico', null,             'Región Metropolitana'),
    ('Clínica Universidad de los Andes',         'Clínica',       'Las Condes',     'Región Metropolitana'),
    ('Oncovida Providencia',                     'Centro Médico', 'Providencia',    'Región Metropolitana'),
    ('IntegraMédica Barcelona',                  'Centro Médico', null,             'Región Metropolitana'),
    ('IntegraMédica Centro',                     'Centro Médico', 'Santiago',       'Región Metropolitana'),
    ('Clínica Dávila',                           'Clínica',       'Recoleta',       'Región Metropolitana'),
    ('IntegraMédica Estación Central',           'Centro Médico', 'Estación Central','Región Metropolitana'),
    ('IntegraMédica Mall Plaza Vespucio',        'Centro Médico', 'La Florida',     'Región Metropolitana'),
    ('IntegraMédica Alto Las Condes',            'Centro Médico', 'Las Condes',     'Región Metropolitana'),
    ('Dávila Ñuñoa',                             'Centro Médico', 'Ñuñoa',          'Región Metropolitana')
),
faltantes as (
  select n.*, row_number() over (order by n.nombre) as rn
  from nuevos n
  where not exists (select 1 from healthcare_center h where h.healthcare_center_name = n.nombre)
)
insert into healthcare_center (id, healthcare_center_id, healthcare_center_name, healthcare_center_type,
                               healthcare_center_comuna_01, healthcare_center_region_01)
select gen_random_uuid(),
       (select coalesce(max(healthcare_center_id), 0) from healthcare_center) + f.rn,
       f.nombre, f.tipo, f.comuna, f.region
from faltantes f;

-- Si healthcare_center_id usa una secuencia, la dejamos alineada con el max.
select setval(pg_get_serial_sequence('public.healthcare_center', 'healthcare_center_id'),
              (select max(healthcare_center_id) from healthcare_center))
where pg_get_serial_sequence('public.healthcare_center', 'healthcare_center_id') is not null;

-- ----------------------------------------------------------------------------
-- 2) MÉDICOS QUE SE FUERON DE QUILICURA → agregar su centro actual
--    (se mantiene el vínculo con Quilicura, no se borra nada)
-- ----------------------------------------------------------------------------
with v(doctor_id, centro) as (
  values
    ('ad69757d-03cc-44cb-87ad-458bcc441d24'::uuid, 'Centro Médico y Dental RedSalud San Miguel'), -- Palma Stange
    ('43489479-1a29-46f9-825d-4229af3830c8'::uuid, 'IntegraMédica Manquehue'),                   -- Bórquez Núñez
    ('43489479-1a29-46f9-825d-4229af3830c8'::uuid, 'Clínica Universidad de los Andes'),
    ('43489479-1a29-46f9-825d-4229af3830c8'::uuid, 'Oncovida Providencia'),
    ('535a9986-d8fc-4119-95ae-1612d0e337e4'::uuid, 'IntegraMédica Barcelona'),                   -- Leiva Figueroa
    ('535a9986-d8fc-4119-95ae-1612d0e337e4'::uuid, 'IntegraMédica Centro'),
    ('535a9986-d8fc-4119-95ae-1612d0e337e4'::uuid, 'Clínica Dávila'),
    ('7889407a-5827-49ac-abc8-cfa283643423'::uuid, 'IntegraMédica Estación Central'),            -- Plane Matus
    ('7889407a-5827-49ac-abc8-cfa283643423'::uuid, 'IntegraMédica Mall Plaza Vespucio'),
    ('c0e2b90f-5fb3-4b30-aedb-934945a1493f'::uuid, 'IntegraMédica Alto Las Condes'),             -- Jiménez Duarte
    ('eb6792ed-7c04-4fea-ae56-a909dd0281d4'::uuid, 'Dávila Ñuñoa')                               -- Salas Mazzei
    -- Rosenfeld (e23d9874-…): verificar antes; dato antiguo = Complejo Hospitalario San José
    -- Mondaca Rebolledo y Sánchez Rodríguez: sin centro encontrado, no se tocan
)
insert into doctor_healthcare_center (doctor_id, healthcare_center_id)
select v.doctor_id, h.healthcare_center_id
from v join healthcare_center h on h.healthcare_center_name = v.centro
where not exists (select 1 from doctor_healthcare_center d
                  where d.doctor_id = v.doctor_id and d.healthcare_center_id = h.healthcare_center_id);

-- ----------------------------------------------------------------------------
-- 3) MÉDICOS QUE SIGUEN EN QUILICURA → agregar sus otros centros RedSalud
-- ----------------------------------------------------------------------------
with v(doctor_id, centro) as (
  values
    ('08d14082-3a7f-4ad2-b956-3fece4d9726a'::uuid, 'Clínica RedSalud Providencia'),               -- Carrasco Araya
    ('164c0c0c-6e83-4608-a452-3f7c43b044fc'::uuid, 'Clínica RedSalud Providencia'),               -- Alvarez Escobar
    ('20f1e2e1-8f31-47a3-ae4b-84ba2bf04308'::uuid, 'Clínica RedSalud Santiago'),                  -- Mauro Rodríguez
    ('20f1e2e1-8f31-47a3-ae4b-84ba2bf04308'::uuid, 'Centro Médico y Dental RedSalud San Miguel'),
    ('4acd0966-8f48-4fe2-b458-fccb27639db5'::uuid, 'Clínica RedSalud Santiago'),                  -- Fernández Sequera
    ('4ff4e070-06a0-45f6-ab45-3c4436899bc3'::uuid, 'Centro Médico y Dental RedSalud Alameda'),    -- Losinno Corazza
    ('4ff4e070-06a0-45f6-ab45-3c4436899bc3'::uuid, 'Centro Médico y Dental RedSalud Conchalí'),
    ('515bd214-89f3-4e7a-be13-610d60fc784e'::uuid, 'Clínica RedSalud Santiago'),                  -- Chapellin
    ('54e50d3a-7218-4156-9a27-2b963dc8f827'::uuid, 'Centro Médico y Dental RedSalud Alameda'),    -- Rodríguez Morales
    ('5b2fd3c4-dbb1-47ee-ae65-47f86772a09d'::uuid, 'Clínica RedSalud Providencia'),               -- De La Llera
    ('5b2fd3c4-dbb1-47ee-ae65-47f86772a09d'::uuid, 'Clínica RedSalud Vitacura'),
    ('68565309-4b4e-48f3-993a-369ae6d402d8'::uuid, 'Clínica RedSalud Providencia'),               -- Vásquez Palma
    ('68565309-4b4e-48f3-993a-369ae6d402d8'::uuid, 'Clínica RedSalud Vitacura'),
    ('75abd414-3ebb-4532-86c3-9f07be48c301'::uuid, 'Clínica RedSalud Santiago'),                  -- Galavis
    ('82d9af55-fa9e-473b-915b-077a9ad11795'::uuid, 'Clínica RedSalud Providencia'),               -- Pinto Grez
    ('9385d198-7323-4528-ba4e-6b34cc580702'::uuid, 'Centro Médico y Dental RedSalud Arauco'),     -- Maya Gimenez
    ('9385d198-7323-4528-ba4e-6b34cc580702'::uuid, 'Clínica RedSalud Santiago'),
    ('9782bd19-d4be-40ab-b282-8e30ca636446'::uuid, 'Clínica RedSalud Santiago'),                  -- Magdaleno
    ('a974c095-b938-422d-bfb2-e6d2a2709697'::uuid, 'Centro Médico y Dental RedSalud Maipú'),      -- Wirth Castro
    ('c88f5946-e825-40ff-91a1-df8cd41f0779'::uuid, 'Clínica RedSalud Santiago'),                  -- Oropeza
    ('e949f56d-a855-48e3-ba33-c2c06e522c52'::uuid, 'Centro Médico y Dental RedSalud Maipú'),      -- Victoriano
    ('f211079c-2577-48f0-b0ef-8cdf24444838'::uuid, 'Clínica RedSalud Providencia'),               -- Terán
    ('f211079c-2577-48f0-b0ef-8cdf24444838'::uuid, 'Centro Médico y Dental RedSalud Alameda'),
    -- Arianna Alzolay ya existe en doctor_profile pero sin centro:
    ('094e116e-fa48-432f-aff8-03d4e0f579da'::uuid, 'Centro Médico y Dental RedSalud Quilicura')
)
insert into doctor_healthcare_center (doctor_id, healthcare_center_id)
select v.doctor_id, h.healthcare_center_id
from v join healthcare_center h on h.healthcare_center_name = v.centro
where not exists (select 1 from doctor_healthcare_center d
                  where d.doctor_id = v.doctor_id and d.healthcare_center_id = h.healthcare_center_id);

-- ----------------------------------------------------------------------------
-- 4) MÉDICOS NUEVOS EN QUILICURA (26)
--    speciality_id / sub_speciality_id según tus tablas:
--      1 Medicina Interna (sub 1 = Cardiología) · 2 Medicina Familiar · 4 Cirugía General
--      6 Ginecología y Obstetricia · 13 Ortopedia y Traumatología · 15 Pediatría · 17 Radiología
--      NULL = Médico Cirujano / medicina general (igual que tus médicos generales actuales)
--    gender: 1 = hombre, 2 = mujer (como en tus datos)
--    run, id_number y fecha de nacimiento quedan NULL (no están en RedSalud).
--    Se omite a la Dra. Javiera Cornejo (su perfil no lista Quilicura: verificar).
-- ----------------------------------------------------------------------------
create temp table _nuevos (
  first_name text, middle_name text, surname text, second_surname text,
  gender int, speciality_id int, sub_speciality_id int,
  background text, speciality_background text, otros_centros text[]
) on commit drop;

insert into _nuevos values
  ('Tania',     'Tamara',           'Muñoz',      'Hernandez',  2, 1,    1,    'Universidad Central de Venezuela', 'CONACEM',                     array['Centro Médico y Dental RedSalud Arauco','Centro Médico y Dental RedSalud San Bernardo']),
  ('Osvaldo',   'Marcial',          'Villagrán',  'Carrasco',   1, 1,    null, 'Universidad Mayor',                'CONACEM',                     array[]::text[]),
  ('Jorge',     'Ricardo',          'Gonzalez',   'Avendaño',   1, 6,    null, 'Universidad del Valle',            'Universidad de la Frontera',  array['Clínica RedSalud Santiago','Centro Médico y Dental RedSalud Barrio Independencia']),
  ('Marco',     'Antonio',          'Astorga',    'Hidalgo',    1, 6,    null, null,                               'CONACEM',                     array['Clínica RedSalud Santiago','Centro Médico y Dental RedSalud Barrio Independencia']),
  ('Omar',      'Hernando',         'Robles',     'Gutiérrez',  1, 15,   null, 'Universidad de Chile',             'Universidad de Chile',        array['Centro Médico y Dental RedSalud Conchalí']),
  ('Carolina',  'Andrea',           'Meza',       'Bertel',     2, 15,   null, 'Universidad de Cartagena',         'Universidad Mayor',           array[]::text[]),
  ('Benjamín',  'Jesús',            'Saavedra',   'Cantillana', 1, 2,    null, 'Universidad de Santiago de Chile', 'Universidad Diego Portales',  array[]::text[]),
  ('Tatiana',   'Lydia',            'Guerra',     'González',   2, 2,    null, 'Instituto Superior de Ciencias Médicas de La Habana', 'CONACEM', array['Centro Médico y Dental RedSalud Conchalí']),
  ('Andrés',    'Esteban',          'San Martín', null,         1, 4,    null, 'Universidad Nacional de Córdoba',  'CONACEM',                     array['Centro Médico y Dental RedSalud Ñuñoa','Clínica RedSalud Vitacura']),
  ('Vicente',   'José',             'Sepúlveda',  'Zambrano',   1, 13,   null, 'Universidad de los Andes',         'Universidad Finis Terrae',    array['Clínica RedSalud Providencia','Clínica RedSalud Vitacura']),
  ('Cristóbal', 'Guillermo',        'Daniel',     'De la Fuente',1, 13,  null, 'Universidad Austral de Chile',     'Universidad de Santiago de Chile', array['Centro Médico y Dental RedSalud Conchalí']),
  ('Felipe',    'Andrés',           'Castillo',   'Vega',       1, 13,   null, 'Universidad Mayor',                'Universidad de Chile',        array['Centro Médico y Dental RedSalud Conchalí']),
  ('Marcel',    'Andre',            'Galle',      'Barbe',      1, 13,   null, 'Universidad del Desarrollo',       'Universidad de los Andes',    array[]::text[]),
  ('Rodrigo',   'Andrés',           'Mendibure',  'Valdés',     1, 13,   null, 'Universidad de Chile',             'Universidad de Chile',        array[]::text[]),
  ('Indira',    'Carolina',         'Requena',    'Lagares',    2, 13,   null, 'Universidad de Carabobo',          'CONACEM',                     array[]::text[]),
  ('Francisco', 'Javier',           'Salgado',    'Lopetegui',  1, 17,   null, 'Universidad Andrés Bello',         'Universidad de los Andes',    array['Centro Médico y Dental RedSalud Arauco','Centro Médico y Dental RedSalud San Bernardo']),
  ('Carola',    'Patricia',         'Mancilla',   'Reyes',      2, 17,   null, 'Universidad Austral de Chile',     'Pontificia Universidad Católica de Chile', array[]::text[]),
  ('Enzo',      'Nicolás',          'Ortega',     'Burgueño',   1, null, null, 'Universidad de Chile',             null, array[]::text[]),
  ('Jaime',     'Esteban',          'Castiblanco','Candia',     1, null, null, 'Universidad Andrés Bello',         null, array[]::text[]),
  ('Jorge',     'Luis',             'Bustamante', 'Rojas',      1, null, null, 'Universidad Nacional Experimental de Los Llanos', null, array['Centro Médico y Dental RedSalud Conchalí']),
  ('José',      null,               'Solarte',    'Flores',     1, null, null, 'Universidad del Zulia',            null, array[]::text[]),
  ('Alexandra', null,               'Giardina',   'Giardina',   2, null, null, 'Universidad Central de Venezuela', null, array['Centro Médico y Dental RedSalud Ñuñoa','Centro Médico y Dental RedSalud La Florida']),
  ('Cielo',     'Karina',           'Garcia',     'Cobo',       2, null, null, 'Universidad Metropolitana',        null, array[]::text[]),
  ('Francisca', 'Jesús',            'Plaza',      'Cifuentes',  2, null, null, 'Universidad de los Andes',         null, array[]::text[]),
  ('Gayna',     null,               'Metellus',   'Atila',      2, null, null, 'Universidad Tecnológica de Santiago', null, array[]::text[]),
  ('Rosalia',   'Veronica',         'Ruiz',       'Varas',      2, null, null, 'Universidad de Guayaquil',         null, array[]::text[]);

-- 4a) Perfil (evita duplicar si ya existe alguien con el mismo nombre y apellidos)
insert into doctor_profile (id, doctor_first_name, doctor_middle_name, doctor_surname, doctor_second_surname,
                            title, gender, speciality_id, sub_speciality_id, background, speciality_background,
                            region, comuna)
select gen_random_uuid(), n.first_name, n.middle_name, n.surname, n.second_surname,
       'Médico Cirujano', n.gender, n.speciality_id, n.sub_speciality_id, n.background, n.speciality_background,
       'Región Metropolitana', 'Quilicura'
from _nuevos n
where not exists (
  select 1 from doctor_profile p
  where p.doctor_first_name = n.first_name
    and p.doctor_surname = n.surname
    and coalesce(p.doctor_second_surname,'') = coalesce(n.second_surname,'')
);

-- 4b) Vínculo con Quilicura + sus otros centros
insert into doctor_healthcare_center (doctor_id, healthcare_center_id)
select p.id, h.healthcare_center_id
from _nuevos n
join doctor_profile p
  on p.doctor_first_name = n.first_name
 and p.doctor_surname = n.surname
 and coalesce(p.doctor_second_surname,'') = coalesce(n.second_surname,'')
cross join lateral unnest(array['Centro Médico y Dental RedSalud Quilicura'] || n.otros_centros) as c(nombre)
join healthcare_center h on h.healthcare_center_name = c.nombre
where not exists (select 1 from doctor_healthcare_center d
                  where d.doctor_id = p.id and d.healthcare_center_id = h.healthcare_center_id);

-- ----------------------------------------------------------------------------
-- 5) VERIFICACIÓN (revisa antes de hacer commit)
-- ----------------------------------------------------------------------------
select h.healthcare_center_name, count(*) as medicos
from doctor_healthcare_center d join healthcare_center h using (healthcare_center_id)
group by 1 order by 2 desc;
-- Esperado: RedSalud Quilicura = 37 + 26 nuevos + Alzolay = 64

-- Si todo se ve bien:
commit;
-- Si algo no cuadra, reemplaza el commit por:  rollback;
