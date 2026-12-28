-- RAM BEAUTÉ: watches, sunglasses, wallets and bracelets are back as the main products, next to the beauty ones.
-- It also adds the electrical appliances. Their prices and descriptions are samples: put yours in the control panel.
-- Run after 7-beauty.sql. Safe to run again: the second time it changes nothing. Orders are not touched.
-- Categories: 0 makeup, 1 skin, 2 hair, 3 body, 4 perfume, 5 watches, 6 sunglasses, 7 wallets, 8 bracelets, 9 electrical appliances.
do $$ begin
if exists (select 1 from pg_constraint where conrelid = 'public.products'::regclass and conname = 'products_category_check' and pg_get_constraintdef(oid) like '%9%') then return; end if;
alter table public.products drop constraint if exists products_category_check;
alter table public.products add constraint products_category_check check (category between 0 and 9);
update public.products set position = position + 20 where id in ('m1','m2','m3','m4','s1','s2','s3','s4','h1','h2','h3','b1','b2','p1','p2','p3');
update public.products set category = category + 5, active = true, position = case when position > 1000 then position - 1000 else position end
  where id in ('w1','w2','w3','w4','g1','g2','g3','x1','x2','x3','x4');
update public.products set featured = id in ('w2','g1','x3','x4','m1','s1','p1')
  where id in ('w1','w2','w3','w4','g1','g2','g3','x1','x2','x3','x4','m1','m2','m3','m4','s1','s2','s3','s4','h1','h2','h3','b1','b2','p1','p2','p3');
update public.products set name_ar = 'عطر خشبي', name_fr = 'Parfum boisé', desc_ar = 'قارورة زجاجية مربعة.', desc_fr = 'Un flacon carré en verre.' where id = 'p1' and name_ar = 'عطر أزرق';
update public.products set desc_ar = 'قارورة زجاجية دائرية.', desc_fr = 'Un flacon rond en verre.' where id = 'p2' and name_ar = 'عطر وردي';
insert into public.products (id, category, name_ar, name_fr, desc_ar, desc_fr, price, photos, facts, featured, position)
select id, category, name_ar, name_fr, desc_ar, desc_fr, price, jsonb_build_array('img/' || id || '.webp', 'img/' || id || '-a.webp', 'img/' || id || '-b.webp'), facts, featured, position from (values
('e1', 9, 'ماكينة حلاقة الشعر', 'Tondeuse à cheveux', 'لقص الشعر في المنزل، مع أمشاط بأطوال مختلفة.', 'Pour couper les cheveux à la maison, avec des peignes de plusieurs longueurs.', 299, '[["الاستعمال","Usage","الشعر","Cheveux"]]'::jsonb, true, 12),
('e2', 9, 'ماكينة تشذيب اللحية', 'Tondeuse à barbe', 'لتحديد اللحية وتقصيرها.', 'Pour tailler la barbe et dessiner ses contours.', 199, '[["الاستعمال","Usage","اللحية","Barbe"]]'::jsonb, false, 13),
('e3', 9, 'مجفف شعر', 'Sèche-cheveux', 'يجفف الشعر بعد الغسل، مع فوهة لتوجيه الهواء.', 'Sèche les cheveux après le lavage, avec un embout pour diriger l’air.', 249, '[["الاستعمال","Usage","الشعر","Cheveux"]]'::jsonb, true, 14),
('e4', 9, 'مكواة تمليس الشعر', 'Lisseur', 'لتمليس الشعر الجاف، خصلة بعد خصلة.', 'Pour lisser les cheveux secs, mèche par mèche.', 279, '[["الاستعمال","Usage","الشعر","Cheveux"]]'::jsonb, false, 15),
('e5', 9, 'فرشاة هواء ساخن', 'Brosse soufflante', 'تجفف الشعر وتصففه في الوقت نفسه.', 'Sèche et coiffe les cheveux en même temps.', 299, '[["الاستعمال","Usage","الشعر","Cheveux"]]'::jsonb, false, 16),
('e6', 9, 'آلة إزالة الشعر', 'Épilateur', 'لإزالة شعر الساقين والذراعين.', 'Pour épiler les jambes et les bras.', 259, '[["الاستعمال","Usage","الجسم","Corps"]]'::jsonb, false, 17)
) v(id, category, name_ar, name_fr, desc_ar, desc_fr, price, facts, featured, position);
update public.settings set data = data || '{"wide_product": "w1"}'::jsonb where data->>'wide_product' = 's1';
end $$;
