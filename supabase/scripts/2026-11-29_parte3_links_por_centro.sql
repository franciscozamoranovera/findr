-- ============================================================================
-- findr · Parte 3 (29-nov-2026): link directo al médico por cada centro
--   1) Quita 5 vínculos con IntegraMédica que no están confirmados (Horalibre desactualizado)
--   2) Agrega doctor_healthcare_center.doctor_center_url (nullable)
--   3) Agrega healthcare_center_urls al FINAL de doctor_search_view_flat
--      (mismas columnas y mismo orden que healthcare_centers; las columnas existentes no cambian)
--   4) Carga los links: perfil RedSalud de cada médico en sus centros RedSalud,
--      + Dávila, Oncovida e IntegraMédica donde están confirmados.
-- ============================================================================
begin;

-- 1) Vínculos no confirmados
delete from doctor_healthcare_center d
using healthcare_center h
where h.healthcare_center_id = d.healthcare_center_id
  and (d.doctor_id, h.healthcare_center_name) in (
    ('43489479-1a29-46f9-825d-4229af3830c8'::uuid, 'IntegraMédica Manquehue'),
    ('535a9986-d8fc-4119-95ae-1612d0e337e4'::uuid, 'IntegraMédica Barcelona'),
    ('535a9986-d8fc-4119-95ae-1612d0e337e4'::uuid, 'IntegraMédica Centro'),
    ('7889407a-5827-49ac-abc8-cfa283643423'::uuid, 'IntegraMédica Estación Central'),
    ('7889407a-5827-49ac-abc8-cfa283643423'::uuid, 'IntegraMédica Mall Plaza Vespucio')
  );

-- 2) Columna nueva
alter table public.doctor_healthcare_center add column if not exists doctor_center_url text;

-- 3) Vista: misma definición + healthcare_center_urls al final
create or replace view public.doctor_search_view_flat with (security_invoker = on) as
 SELECT dp.id,
    dp.region,
    dp.comuna,
    dp.doctor_first_name,
    dp.doctor_surname,
    dp.doctor_second_surname,
    dp.private_practice_address,
    dp.profile_photo,
    dp.gender,
    concat(dp.doctor_first_name, ' ', dp.doctor_surname, ' ', dp.doctor_second_surname) AS full_name,
    s.speciality_name,
    ss.sub_speciality_name,
    COALESCE(array_agg(DISTINCT di.disease_name) FILTER (WHERE di.disease_name IS NOT NULL), ARRAY[]::text[]) AS diseases,
    COALESCE(array_agg(DISTINCT dp.about) FILTER (WHERE dp.about IS NOT NULL), ARRAY[]::text[]) AS about,
    COALESCE(array_agg(DISTINCT dp.healthcare_center_url) FILTER (WHERE dp.healthcare_center_url IS NOT NULL), ARRAY[]::text[]) AS healthcare_center_url,
    COALESCE(array_agg(DISTINCT dp.background) FILTER (WHERE dp.background IS NOT NULL), ARRAY[]::text[]) AS background,
    array_to_string(array_agg(DISTINCT di.disease_name) FILTER (WHERE di.disease_name IS NOT NULL), ', '::text) AS diseases_text,
    COALESCE(array_agg(DISTINCT pt.prevision_type_name) FILTER (WHERE pt.prevision_type_name IS NOT NULL), ARRAY[]::text[]) AS previsiones,
    COALESCE(array_agg(DISTINCT att.attention_type_name) FILTER (WHERE att.attention_type_name IS NOT NULL), ARRAY[]::text[]) AS attention_types,
    COALESCE(array_agg(DISTINCT hc.healthcare_center_name) FILTER (WHERE hc.healthcare_center_name IS NOT NULL), ARRAY[]::text[]) AS healthcare_centers,
        CASE
            WHEN dp.private_practice_address IS NULL THEN ARRAY[]::text[]
            ELSE ARRAY[dp.private_practice_address]
        END AS private_practice_addresses,
    COALESCE(ra.total_reviews, 0::bigint) AS total_reviews,
    COALESCE(ra.promedio_general, 0::numeric) AS promedio_general,
    COALESCE(ra.promedio_atencion, 0::numeric) AS promedio_atencion,
    COALESCE(ra.promedio_comunicacion, 0::numeric) AS promedio_comunicacion,
    COALESCE(ra.promedio_conocimiento, 0::numeric) AS promedio_conocimiento,
    COALESCE(ra.promedio_recomendacion, 0::numeric) AS promedio_recomendacion,
    COALESCE(ra.promedio_continuidad, 0::numeric) AS promedio_continuidad,
    COALESCE(( SELECT jsonb_agg(jsonb_build_object('id', i.id, 'title', i.investigation_and_projects_title, 'type', i.investigation_and_projects_type, 'body', i.investigation_and_projects_body, 'init_date', i.init_date, 'end_date', i.end_date) ORDER BY i.init_date DESC NULLS LAST) AS jsonb_agg
           FROM investigation_and_projects i
          WHERE i.doctor_id = dp.id), '[]'::jsonb) AS investigation_and_projects,
    COALESCE(( SELECT array_agg(COALESCE(x.doctor_center_url, ''::text) ORDER BY h2.healthcare_center_name)
           FROM doctor_healthcare_center x
             JOIN healthcare_center h2 ON h2.healthcare_center_id = x.healthcare_center_id
          WHERE x.doctor_id = dp.id), ARRAY[]::text[]) AS healthcare_center_urls
   FROM doctor_profile dp
     LEFT JOIN speciality s ON dp.speciality_id = s.speciality_id
     LEFT JOIN sub_speciality ss ON dp.sub_speciality_id = ss.sub_speciality_id
     LEFT JOIN doctor_disease dd ON dd.doctor_id = dp.id
     LEFT JOIN diseases di ON di.disease_id = dd.disease_id
     LEFT JOIN doctor_prevision dop ON dop.doctor_id = dp.id
     LEFT JOIN prevision_type pt ON pt.prevision_type_id = dop.prevision_key_id
     LEFT JOIN doctor_attention_type datt ON datt.doctor_id = dp.id
     LEFT JOIN attention_type att ON att.attention_type_id = datt.attention_type_id
     LEFT JOIN doctor_healthcare_center dhc ON dhc.doctor_id = dp.id
     LEFT JOIN healthcare_center hc ON hc.healthcare_center_id = dhc.healthcare_center_id
     LEFT JOIN review_analitycs_by_sub_speciality_and_center ra ON dp.id = ra.doctor_id
  GROUP BY dp.id, dp.region, dp.comuna, dp.doctor_first_name, dp.doctor_surname, dp.doctor_second_surname, dp.private_practice_address, dp.profile_photo, dp.gender, dp.background, dp.about, dp.healthcare_center_url, s.speciality_name, ss.sub_speciality_name, ra.total_reviews, ra.promedio_general, ra.promedio_atencion, ra.promedio_comunicacion, ra.promedio_conocimiento, ra.promedio_recomendacion, ra.promedio_continuidad;

-- 4a) Perfil RedSalud → todos los centros RedSalud del médico (médicos existentes, por id)
with rs(doctor_id, slug) as (values
  ('68565309-4b4e-48f3-993a-369ae6d402d8'::uuid,'cirugia-general-adulto/dr-jaime-alejandro-ernesto-vasquez-palma'),
  ('08d14082-3a7f-4ad2-b956-3fece4d9726a'::uuid,'cirugia-general-adulto/dr-sergio-antonio-carrasco-araya'),
  ('1b3942fb-31fe-4c7d-b253-316dc47634b9'::uuid,'medico-cirujano/dr-felipe-eduardo-lopez-munoz'),
  ('1c26f8f1-889b-49ad-b4e6-aac5d96f12fd'::uuid,'medico-cirujano/dra-antonia-nicole-de-jesus-barrera-pereira'),
  ('20f1e2e1-8f31-47a3-ae4b-84ba2bf04308'::uuid,'obstetricia-y-ginecologia/dr-mauro-alexander-rodriguez'),
  ('2695c149-e5f4-4bc8-9de3-4f76ecd3e25a'::uuid,'medico-cirujano/dr-jose-leonardo-andrade-basto'),
  ('29b95bc1-a37f-4c75-8b97-806923e234a3'::uuid,'medico-cirujano/dr-jaime-alex-adaros-gallardo'),
  ('4acd0966-8f48-4fe2-b458-fccb27639db5'::uuid,'obstetricia-y-ginecologia/dr-carlos-julio-fernandez-sequera'),
  ('4ff4e070-06a0-45f6-ab45-3c4436899bc3'::uuid,'traumatologia-de-rodilla/dr-agustin-mario-losinno-corazza'),
  ('54e50d3a-7218-4156-9a27-2b963dc8f827'::uuid,'medico-cirujano/dra-arelys-del-carmen-rodriguez-morales'),
  ('515bd214-89f3-4e7a-be13-610d60fc784e'::uuid,'obstetricia-y-ginecologia/dra-ylayaly-oriana-chapellin'),
  ('75abd414-3ebb-4532-86c3-9f07be48c301'::uuid,'obstetricia-y-ginecologia/dra-sarait-del-mar-galavis-galaviz'),
  ('86fed754-356e-4cbe-ac0f-1de175e25198'::uuid,'pediatria/dr-gustavo-adolfo-lanz-petrocelli'),
  ('9385d198-7323-4528-ba4e-6b34cc580702'::uuid,'otorrinolaringologia/dra-rosymar-del-valle-maya-gimenez'),
  ('93f77b9c-90d8-455b-8d5b-80624f790b09'::uuid,'medico-cirujano/dr-sergio-daniel-cardona-campos'),
  ('9782bd19-d4be-40ab-b282-8e30ca636446'::uuid,'obstetricia-y-ginecologia/dra-jennifer-alexandra-magdaleno-ferrer'),
  ('ab842f18-7ff4-4b7a-b92c-a9456915c3c3'::uuid,'medico-cirujano/dr-daniela-gabriela-perez-jimenez'),
  ('b81c4a59-4068-4bde-8f88-4a901d58f9cf'::uuid,'medico-cirujano/dra-esperanza-barham-abu-muhor'),
  ('afe2d006-73b8-4c64-aaac-c12dce9e73ca'::uuid,'medico-cirujano/dra-annys-alejandra-herrera-martinez'),
  ('c88f5946-e825-40ff-91a1-df8cd41f0779'::uuid,'obstetricia-y-ginecologia/dr-yugenny-hiliana-oropeza-soto'),
  ('d37db66a-4544-4120-bb11-edc102f5cc37'::uuid,'medico-cirujano/dra-kiverlin-charol-gomez-castillo'),
  ('e949f56d-a855-48e3-ba33-c2c06e522c52'::uuid,'neurologia-adulto/dr-rene-nicolas-victoriano-belmar'),
  ('f211079c-2577-48f0-b0ef-8cdf24444838'::uuid,'cirugia-general-adulto/dr-jose-antonio-teran-fuenmayor'),
  ('ad69757d-03cc-44cb-87ad-458bcc441d24'::uuid,'cardiologia-adulto/dr-andres-patricio-palma-stange'),
  ('a974c095-b938-422d-bfb2-e6d2a2709697'::uuid,'traumatologia-de-rodilla/dr-hans-christopher-wirth-castro'),
  ('164c0c0c-6e83-4608-a452-3f7c43b044fc'::uuid,'urologia-adulto/dr-stuart-oliver-alvarez-escobar'),
  ('5b2fd3c4-dbb1-47ee-ae65-47f86772a09d'::uuid,'urologia-adulto/dr-juan-de-la-llera-kurth'),
  ('82d9af55-fa9e-473b-915b-077a9ad11795'::uuid,'urologia-adulto/dr-francisco-javier-pinto-grez'),
  ('db16f31a-dc1c-474c-aa96-aa17f070d303'::uuid,'traumatologia-y-ortopedia/dr-juan-paulo-sandoval-amado'),
  ('094e116e-fa48-432f-aff8-03d4e0f579da'::uuid,'medico-cirujano/dra-arianna-jose-alzolay-belisario')
)
update doctor_healthcare_center d
set doctor_center_url = 'https://www.redsalud.cl/profesionales/' || rs.slug
from rs, healthcare_center h
where d.doctor_id = rs.doctor_id
  and h.healthcare_center_id = d.healthcare_center_id
  and h.healthcare_center_name ilike '%RedSalud%';

-- 4b) Perfil RedSalud → médicos nuevos (por nombre, solo los cargados hoy sin RUT en Quilicura)
with rs(first_name, surname, second_surname, slug) as (values
  ('Tania','Muñoz','Hernandez','cardiologia-adulto/dra-tania-tamara-munoz-hernandez'),
  ('Osvaldo','Villagrán','Carrasco','medicina-interna/dr-osvaldo-marcial-villagran-carrasco'),
  ('Jorge','Gonzalez','Avendaño','obstetricia-y-ginecologia/dr-jorge-ricardo-gonzalez-avendano'),
  ('Marco','Astorga','Hidalgo','ginecologia-endometriosis/dr-marco-antonio-astorga-hidalgo'),
  ('Omar','Robles','Gutiérrez','pediatria/dr-omar-hernando-robles-gutierrez'),
  ('Carolina','Meza','Bertel','pediatria/dra-carolina-andrea-meza-bertel'),
  ('Benjamín','Saavedra','Cantillana','medicina-familiar/dr-benjamin-jesus-saavedra-cantillana'),
  ('Tatiana','Guerra','González','medicina-familiar/dra-tatiana-lydia-guerra-gonzalez'),
  ('Andrés','San Martín',null,'cirugia-bariatrica/dr-andres-esteban-san-martin'),
  ('Vicente','Sepúlveda','Zambrano','traumatologia-de-rodilla/dr-vicente-jose-sepulveda-zambrano'),
  ('Cristóbal','Daniel','De la Fuente','traumatologia-y-ortopedia/dr-cristobal-guillermo-daniel-de-la-fuente'),
  ('Felipe','Castillo','Vega','traumatologia-y-ortopedia/dr-felipe-andres-castillo-vega'),
  ('Marcel','Galle','Barbe','traumatologia-y-ortopedia/dr-marcel-andre-galle-barbe'),
  ('Rodrigo','Mendibure','Valdés','traumatologia-y-ortopedia/dr-rodrigo-andres-mendibure-valdes'),
  ('Indira','Requena','Lagares','traumatologia-y-ortopedia/dra-indira-carolina-requena-lagares'),
  ('Francisco','Salgado','Lopetegui','imagenologia/dr-francisco-javier-salgado-lopetegui'),
  ('Carola','Mancilla','Reyes','imagenologia/dra-carola-patricia-mancilla-reyes'),
  ('Enzo','Ortega','Burgueño','medico-cirujano/dr-enzo-nicolas-ortega-burgueno'),
  ('Jaime','Castiblanco','Candia','medico-cirujano/dr-jaime-esteban-castiblanco-candia'),
  ('Jorge','Bustamante','Rojas','medico-cirujano/dr-jorge-luis-bustamante-rojas'),
  ('José','Solarte','Flores','medico-cirujano/dr-jose-solarte-flores'),
  ('Alexandra','Giardina','Giardina','medico-cirujano/dra-alexandra-giardina-giardina'),
  ('Cielo','Garcia','Cobo','medico-cirujano/dra-cielo-karina-garcia-cobo'),
  ('Francisca','Plaza','Cifuentes','medico-cirujano/dra-francisca-jesus-plaza-cifuentes'),
  ('Gayna','Metellus','Atila','medico-cirujano/dra-gayna-metellus-atila'),
  ('Rosalia','Ruiz','Varas','medico-cirujano/dra-rosalia-veronica-ruiz-varas')
)
update doctor_healthcare_center d
set doctor_center_url = 'https://www.redsalud.cl/profesionales/' || rs.slug
from rs, doctor_profile p, healthcare_center h
where p.doctor_first_name = rs.first_name and p.doctor_surname = rs.surname
  and coalesce(p.doctor_second_surname,'') = coalesce(rs.second_surname,'')
  and p.run is null and p.comuna = 'Quilicura'
  and d.doctor_id = p.id
  and h.healthcare_center_id = d.healthcare_center_id
  and h.healthcare_center_name ilike '%RedSalud%';

-- 4c) Otros centros confirmados
with o(doctor_id, centro, url) as (values
  ('535a9986-d8fc-4119-95ae-1612d0e337e4'::uuid, 'Clínica Dávila', 'https://www.davila.cl/medicos/leiva-figueroa-miguel'),
  ('eb6792ed-7c04-4fea-ae56-a909dd0281d4'::uuid, 'Dávila Ñuñoa', 'https://www.davila.cl/medicos/salas-mazzei-sebastian'),
  ('43489479-1a29-46f9-825d-4229af3830c8'::uuid, 'Oncovida Providencia', 'https://oncovida.cl/eduardo-borquez/'),
  ('c0e2b90f-5fb3-4b30-aedb-934945a1493f'::uuid, 'IntegraMédica Alto Las Condes', 'https://www.integramedica.cl/nuestros-especialistas/dr-a-constanza-del-pilar-jimenez-duarte')
)
update doctor_healthcare_center d
set doctor_center_url = o.url
from o, healthcare_center h
where d.doctor_id = o.doctor_id and h.healthcare_center_id = d.healthcare_center_id and h.healthcare_center_name = o.centro;

-- Control
do $$
declare n_links int; n_urls int; n_prof int;
begin
  select count(*) into n_links from doctor_healthcare_center;
  select count(*) into n_urls from doctor_healthcare_center where doctor_center_url is not null;
  select count(*) into n_prof from doctor_profile;
  if n_links <> 113 or n_prof <> 67 or n_urls < 80 then
    raise exception 'Control falló: links=%, con_url=%, medicos=%', n_links, n_urls, n_prof;
  end if;
end $$;

commit;
