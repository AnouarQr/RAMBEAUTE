-- RAM BEAUTÉ: five beauty categories and sample products. Run after 6-reviews.sql, and only once the new site is online.
-- Safe to run again: it does nothing the second time, so products you deleted or changed stay as you left them.
-- The old sample watches, sunglasses, wallets and bracelets are hidden, not deleted. Orders are not touched.
do $$ begin
if exists (select 1 from pg_constraint where conrelid = 'public.products'::regclass and conname = 'products_category_check' and pg_get_constraintdef(oid) like '%4%') then return; end if;
alter table public.products drop constraint if exists products_category_check;
alter table public.products add constraint products_category_check check (category between 0 and 4);
update public.products set active = false, featured = false, position = position + 1000 where id in ('w1','w2','w3','w4','g1','g2','g3','x1','x2','x3','x4');
update public.settings set data = data || '{"wide_product": "s1"}'::jsonb where coalesce(data->>'wide_product', 'w1') = 'w1';
-- Categories: 0 makeup, 1 skin, 2 hair, 3 body, 4 perfume. Prices and descriptions are samples: put yours in the control panel.
insert into public.products (id, category, name_ar, name_fr, desc_ar, desc_fr, price, photos, facts, featured, position)
select id, category, name_ar, name_fr, desc_ar, desc_fr, price, jsonb_build_array('img/' || id || '.webp', 'img/' || id || '-a.webp', 'img/' || id || '-b.webp'), facts, featured, position from (values
('m1', 0, 'أحمر شفاه', 'Rouge à lèvres', 'لون أحمر واضح، في عبوة صغيرة تناسب الحقيبة.', 'Un rouge franc, dans un étui qui tient dans le sac.', 89, '[["اللون","Couleur","أحمر","Rouge"],["الاستعمال","Usage","الشفاه","Lèvres"]]'::jsonb, true, 1),
('m2', 0, 'كريم أساس', 'Fond de teint', 'سائل يوضع باليد أو بالإسفنجة. اختر الدرجة الأقرب إلى لون بشرتك.', 'Fluide, à appliquer au doigt ou à l’éponge. Choisissez la teinte la plus proche de votre peau.', 149, '[["القوام","Texture","سائل","Fluide"],["الاستعمال","Usage","الوجه","Visage"]]', false, 2),
('m3', 0, 'ماسكارا سوداء', 'Mascara noir', 'فرشاة رفيعة تصل إلى الرموش القصيرة أيضاً.', 'Une brosse fine qui atteint aussi les petits cils.', 99, '[["اللون","Couleur","أسود","Noir"],["الاستعمال","Usage","الرموش","Cils"]]', true, 3),
('m4', 0, 'أحمر خدود', 'Blush', 'بودرة وردية في علبة بمرآة.', 'Une poudre rosée, dans un boîtier avec miroir.', 119, '[["اللون","Couleur","وردي","Rose"],["القوام","Texture","بودرة","Poudre"]]', false, 4),
('s1', 1, 'سيروم للوجه', 'Sérum visage', 'بضع قطرات على وجه نظيف، قبل الكريم.', 'Quelques gouttes sur une peau propre, avant la crème.', 159, '[["القوام","Texture","سائل خفيف","Fluide léger"],["العبوة","Flacon","زجاج بقطّارة","Verre, avec pipette"]]', true, 5),
('s2', 1, 'كريم للوجه', 'Crème visage', 'كريم يومي يوضع بعد غسل الوجه.', 'Une crème de tous les jours, après le nettoyage.', 139, '[["القوام","Texture","كريم","Crème"],["العبوة","Format","علبة","Pot"]]', true, 6),
('s3', 1, 'غسول للوجه', 'Nettoyant visage', 'يوضع على وجه مبلل ثم يُشطف بالماء.', 'À appliquer sur peau mouillée, puis à rincer.', 89, '[["القوام","Texture","جل","Gel"],["العبوة","Format","قارورة بمضخة","Flacon pompe"]]', false, 7),
('s4', 1, 'واقي شمس', 'Crème solaire', 'يوضع قبل الخروج، ويُعاد وضعه خلال النهار.', 'À mettre avant de sortir, puis à renouveler dans la journée.', 129, '[["القوام","Texture","كريم","Crème"],["العبوة","Format","أنبوب","Tube"]]', false, 8),
('h1', 2, 'شامبو', 'Shampoing', 'للاستعمال على شعر مبلل، ثم يُشطف جيداً.', 'Sur cheveux mouillés, puis bien rincer.', 79, '[["العبوة","Format","قارورة بمضخة","Flacon pompe"],["الاستعمال","Usage","الشعر","Cheveux"]]', false, 9),
('h2', 2, 'زيت للشعر', 'Huile pour cheveux', 'كمية صغيرة على الأطراف تكفي.', 'Une petite quantité sur les pointes suffit.', 99, '[["القوام","Texture","زيت","Huile"],["العبوة","Flacon","زجاج","Verre"]]', true, 10),
('h3', 2, 'قناع للشعر', 'Masque pour cheveux', 'يوضع بعد الشامبو، يُترك بضع دقائق ثم يُشطف.', 'Après le shampoing : laisser quelques minutes, puis rincer.', 109, '[["القوام","Texture","كريم كثيف","Crème épaisse"],["العبوة","Format","علبة","Pot"]]', false, 11),
('b1', 3, 'لوشن للجسم', 'Lait pour le corps', 'يوضع بعد الاستحمام على بشرة جافة.', 'À appliquer après la douche, sur peau sèche.', 95, '[["القوام","Texture","لوشن","Lait"],["العبوة","Format","قارورة بمضخة","Flacon pompe"]]', false, 12),
('b2', 3, 'كريم لليدين', 'Crème pour les mains', 'أنبوب صغير يبقى معك في الحقيبة.', 'Un petit tube à garder dans le sac.', 49, '[["القوام","Texture","كريم","Crème"],["العبوة","Format","أنبوب","Tube"]]', true, 13),
('p1', 4, 'عطر أزرق', 'Parfum bleu', 'قارورة زجاجية مربعة بغطاء كحلي.', 'Un flacon carré en verre, bouchon bleu marine.', 249, '[["النوع","Type","بخاخ","Vaporisateur"],["العبوة","Flacon","زجاج","Verre"]]', true, 14),
('p2', 4, 'عطر وردي', 'Parfum rose', 'قارورة زجاجية دائرية بغطاء فضي.', 'Un flacon rond en verre, bouchon argenté.', 229, '[["النوع","Type","بخاخ","Vaporisateur"],["العبوة","Flacon","زجاج","Verre"]]', false, 15),
('p3', 4, 'بخاخ معطر للجسم', 'Brume parfumée', 'عطر خفيف للاستعمال اليومي.', 'Un parfum léger pour tous les jours.', 89, '[["النوع","Type","بخاخ","Brume"],["الاستعمال","Usage","الجسم","Corps"]]', false, 16)
) v(id, category, name_ar, name_fr, desc_ar, desc_fr, price, facts, featured, position);
end $$;
