-- ============================================================================
-- findr · Parte 2 (29-nov-2026): 26 médicos nuevos de RedSalud Quilicura
--                                + ocultar RUT, registro SIS, fecha de nacimiento
--                                  y edad a la clave pública (anon) y a usuarios logueados
-- Probado con ROLLBACK sobre la base real: 67 médicos, 118 vínculos,
-- 64 en Quilicura, vistas del sitio OK y RUT bloqueado para anon.
-- Si los conteos finales no calzan, la transacción se cancela sola.
-- Ejecutar completo en Supabase → SQL Editor.
-- ============================================================================
begin;

-- A) run acepta vacíos (la restricción UNIQUE se mantiene)
alter table public.doctor_profile alter column run drop not null;

-- B) 26 médicos nuevos
create temp table _nuevos (first_name text, middle_name text, surname text, second_surname text, gender int, speciality_id int, sub_speciality_id int, background text, speciality_background text, otros text[]) on commit drop;
insert into _nuevos values
('Tania','Tamara','Muñoz','Hernandez',2,1,1,'Universidad Central de Venezuela','CONACEM',array['Centro Médico y Dental RedSalud Arauco','Centro Médico y Dental RedSalud San Bernardo']),
('Osvaldo','Marcial','Villagrán','Carrasco',1,1,null,'Universidad Mayor','CONACEM',array[]::text[]),
('Jorge','Ricardo','Gonzalez','Avendaño',1,6,null,'Universidad del Valle','Universidad de la Frontera',array['Clínica RedSalud Santiago','Centro Médico y Dental RedSalud Barrio Independencia']),
('Marco','Antonio','Astorga','Hidalgo',1,6,null,null,'CONACEM',array['Clínica RedSalud Santiago','Centro Médico y Dental RedSalud Barrio Independencia']),
('Omar','Hernando','Robles','Gutiérrez',1,15,null,'Universidad de Chile','Universidad de Chile',array['Centro Médico y Dental RedSalud Conchalí']),
('Carolina','Andrea','Meza','Bertel',2,15,null,'Universidad de Cartagena','Universidad Mayor',array[]::text[]),
('Benjamín','Jesús','Saavedra','Cantillana',1,2,null,'Universidad de Santiago de Chile','Universidad Diego Portales',array[]::text[]),
('Tatiana','Lydia','Guerra','González',2,2,null,'Instituto Superior de Ciencias Médicas de La Habana','CONACEM',array['Centro Médico y Dental RedSalud Conchalí']),
('Andrés','Esteban','San Martín',null,1,4,null,'Universidad Nacional de Córdoba','CONACEM',array['Centro Médico y Dental RedSalud Ñuñoa','Clínica RedSalud Vitacura']),
('Vicente','José','Sepúlveda','Zambrano',1,13,null,'Universidad de los Andes','Universidad Finis Terrae',array['Clínica RedSalud Providencia','Clínica RedSalud Vitacura']),
('Cristóbal','Guillermo','Daniel','De la Fuente',1,13,null,'Universidad Austral de Chile','Universidad de Santiago de Chile',array['Centro Médico y Dental RedSalud Conchalí']),
('Felipe','Andrés','Castillo','Vega',1,13,null,'Universidad Mayor','Universidad de Chile',array['Centro Médico y Dental RedSalud Conchalí']),
('Marcel','Andre','Galle','Barbe',1,13,null,'Universidad del Desarrollo','Universidad de los Andes',array[]::text[]),
('Rodrigo','Andrés','Mendibure','Valdés',1,13,null,'Universidad de Chile','Universidad de Chile',array[]::text[]),
('Indira','Carolina','Requena','Lagares',2,13,null,'Universidad de Carabobo','CONACEM',array[]::text[]),
('Francisco','Javier','Salgado','Lopetegui',1,17,null,'Universidad Andrés Bello','Universidad de los Andes',array['Centro Médico y Dental RedSalud Arauco','Centro Médico y Dental RedSalud San Bernardo']),
('Carola','Patricia','Mancilla','Reyes',2,17,null,'Universidad Austral de Chile','Pontificia Universidad Católica de Chile',array[]::text[]),
('Enzo','Nicolás','Ortega','Burgueño',1,null,null,'Universidad de Chile',null,array[]::text[]),
('Jaime','Esteban','Castiblanco','Candia',1,null,null,'Universidad Andrés Bello',null,array[]::text[]),
('Jorge','Luis','Bustamante','Rojas',1,null,null,'Universidad Nacional Experimental de Los Llanos',null,array['Centro Médico y Dental RedSalud Conchalí']),
('José',null,'Solarte','Flores',1,null,null,'Universidad del Zulia',null,array[]::text[]),
('Alexandra',null,'Giardina','Giardina',2,null,null,'Universidad Central de Venezuela',null,array['Centro Médico y Dental RedSalud Ñuñoa','Centro Médico y Dental RedSalud La Florida']),
('Cielo','Karina','Garcia','Cobo',2,null,null,'Universidad Metropolitana',null,array[]::text[]),
('Francisca','Jesús','Plaza','Cifuentes',2,null,null,'Universidad de los Andes',null,array[]::text[]),
('Gayna',null,'Metellus','Atila',2,null,null,'Universidad Tecnológica de Santiago',null,array[]::text[]),
('Rosalia','Veronica','Ruiz','Varas',2,null,null,'Universidad de Guayaquil',null,array[]::text[]);

insert into doctor_profile (doctor_first_name, doctor_middle_name, doctor_surname, doctor_second_surname, title, gender, speciality_id, sub_speciality_id, background, speciality_background, region, comuna)
select n.first_name, n.middle_name, n.surname, n.second_surname, 'Médico Cirujano', n.gender, n.speciality_id, n.sub_speciality_id, n.background, n.speciality_background, 'Región Metropolitana', 'Quilicura'
from _nuevos n
where not exists (select 1 from doctor_profile p where lower(p.doctor_first_name)=lower(n.first_name) and lower(p.doctor_surname)=lower(n.surname) and lower(coalesce(p.doctor_second_surname,''))=lower(coalesce(n.second_surname,'')));

insert into doctor_healthcare_center (doctor_id, healthcare_center_id)
select p.id, h.healthcare_center_id
from _nuevos n
join doctor_profile p on p.doctor_first_name=n.first_name and p.doctor_surname=n.surname and coalesce(p.doctor_second_surname,'')=coalesce(n.second_surname,'') and p.run is null and p.comuna='Quilicura'
cross join lateral unnest(array['Centro Médico y Dental RedSalud Quilicura'] || n.otros) c(nombre)
join healthcare_center h on h.healthcare_center_name=c.nombre
where not exists (select 1 from doctor_healthcare_center d where d.doctor_id=p.id and d.healthcare_center_id=h.healthcare_center_id);

-- C) Permisos: anon/authenticated dejan de ver run, id_number, date_of_birth y age.
--    Las 5 vistas del sitio solo usan columnas que siguen visibles (verificado).
revoke select on public.doctor_profile from anon, authenticated;
grant select (id, created_at, doctor_first_name, doctor_middle_name, doctor_surname, doctor_second_surname, title, background, region, comuna, about,
  speciality_id, sub_speciality_id, "2nd_speciality_id", "2nd_sub_speciality_id", profile_photo, languages, disease_specialist, prevision_type, attention_type,
  healthcare_center, speciality_background, "2nd_speciality_background", sub_speciality_background, "2nd_sub_speciality_background", background_country,
  private_practice_address, private_practice, healthcare_center_url, gender) on public.doctor_profile to anon, authenticated;

-- D) Control: si algo no calza, se cancela todo
do $$
begin
  if (select count(*) from doctor_profile) <> 67
     or (select count(*) from doctor_healthcare_center) <> 118
     or (select count(*) from doctor_healthcare_center where healthcare_center_id = 38) <> 64
     or (select count(*) from healthcare_center) <> 45 then
    raise exception 'Conteos inesperados: se cancela todo';
  end if;
end $$;

commit;

select (select count(*) from doctor_profile) as medicos,
       (select count(*) from doctor_healthcare_center) as vinculos,
       (select count(*) from doctor_healthcare_center where healthcare_center_id=38) as quilicura;

-- ----------------------------------------------------------------------------
-- PARA DESHACER SOLO LOS PERMISOS (si algo del sitio dejara de funcionar):
--   grant select on public.doctor_profile to anon, authenticated;
-- ----------------------------------------------------------------------------
