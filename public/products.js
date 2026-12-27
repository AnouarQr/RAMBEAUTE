/* The one list of products and prices: the pages show it and the server charges from it.
   id: [Arabic name, French name, price, old price (only for a discount)] */
const P={w1:['ساعة ذهبية','Montre dorée',650],
w2:['ساعة زرقاء','Montre bleue',890],
w3:['ساعة بيضاء','Montre blanche',470,580],
w4:['ساعة سوداء','Montre noire',590,720],
g1:['نظارة شمسية سوداء','Lunettes noires',240],
g2:['نظارة شمسية ذهبية','Lunettes dorées',240,320],
g3:['نظارة شمسية خضراء','Lunettes vertes',260],
x3:['حافظة بطاقات','Porte-cartes',190],
x4:['سوار أسود','Bracelet noir',120],
x1:['محفظة جلدية','Portefeuille',280],
x2:['سوار فضي','Bracelet argenté',180]};
if(typeof module!=='undefined')module.exports=P;
