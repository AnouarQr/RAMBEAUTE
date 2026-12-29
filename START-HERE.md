# RAM BEAUTÉ: put the shop online

How it works inside: `ARCHITECTURE.md`.

The shop is in `public/`, the server in `api/`, the database in `supabase/`. The owner's page is at `/admin`.

## 1. Database (Supabase)
1. On supabase.com, create a project. Pick a region in Europe. Keep the database password somewhere safe.
2. **SQL Editor > New query**: paste all of `supabase/1-schema.sql`, press **Run**.
3. **Authentication > Users > Add user**: the owner's email and a strong password. Tick "Auto Confirm User".
4. **SQL Editor**: paste `supabase/2-add-owner.sql`, put that same email in it, press **Run**. It must answer with one row.
5. **SQL Editor**: paste all of `supabase/3-admin.sql`, press **Run**. This adds products, stock, delivery, settings and the photo storage.
6. **SQL Editor**: paste all of `supabase/4-orders.sql`, press **Run**. This lets the owner write and correct orders in the panel.
7. **SQL Editor**: paste all of `supabase/5-tracking.sql`, press **Run**. This lets customers follow their order.
8. **SQL Editor**: paste all of `supabase/6-reviews.sql`, press **Run**. This adds reviews and the warning for refused parcels.
9. **SQL Editor**: paste all of `supabase/7-beauty.sql`, press **Run**. This adds the five beauty categories and 16 sample products, and hides the old samples. On a shop that is already online, push the new site first, then run this.
10. **SQL Editor**: paste all of `supabase/8-together.sql`, press **Run**. This adds the electrical appliances alongside beauty and older sample categories.
11. **SQL Editor**: paste all of `supabase/9-cosmetics-electronics-only.sql`, press **Run**. This keeps only beauty and electrical appliances in the catalog and admin. Existing order history is preserved.
12. **Authentication > Sign In / Providers**: turn off "Allow new users to sign up".

## 2. Keys
In **Project Settings** (API Keys and Data API) find these three values:

| Name | Value |
|---|---|
| `SUPABASE_URL` | `https://xxxx.supabase.co` |
| `SUPABASE_PUBLISHABLE_KEY` | starts with `sb_publishable_` |
| `SUPABASE_SECRET_KEY` | starts with `sb_secret_`. **Never put it in a chat, an email or GitHub.** |

To try it on this computer: copy `.env.example` to `.env.local`, fill in the three values, run `npm run dev`, open http://127.0.0.1:3000

## 3. Online (Vercel)
1. On vercel.com: **Add New > Project**, choose the GitHub repository.
2. Leave the build settings as they are. Add the three values above under **Environment Variables**.
3. Press **Deploy**. Every push to GitHub updates the site.

## 4. Check it
1. Order something from your phone. An order number `RL-......` must appear.
2. Open `/admin`, sign in, find the order, mark it confirmed, then delivered. Delete it.
3. Do the same in French, and try the WhatsApp button.

## Change things
Everything daily is in `/admin`, on a phone or a computer:
- **Overview:** sales, orders, what needs attention, best sellers.
- **Orders:** write an order taken by phone or WhatsApp, correct one before confirming it, confirm, ship, deliver, cancel, private notes, print, Excel file. Stock goes down when an order is confirmed and comes back if it is cancelled.
- **Products:** add, hide, reorder, prices, discounts, stock, photos.
- **Customers**, **Delivery** (price per city, free from an amount) and **Site** (WhatsApp, phone, Instagram, notice, titles, category names and photos, delivery and return answers).

A change shows in the shop within about a minute.

**Telegram message for each new order (optional):** create a Telegram bot, then add `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID` in Vercel. The alert includes the customer's name, city, order number and total; it does not include their phone or street address.

## Before real customers
- [ ] Real products, prices and photos. The current ones are samples.
- [ ] The client's WhatsApp number, phone and Instagram, in `/admin` > Site.
- [ ] Delivery times and return rules, in `/admin` > Site. They stay hidden until written.
- [ ] A hosting plan that allows a business site. Vercel's free plan does not.
- [ ] Supabase free projects pause when unused for a week. Use a paid plan for the live shop.
- [ ] A privacy text, and a check of Moroccan law 09-08 (CNDP) by a qualified person: the shop stores names, phones and addresses.
- [ ] Remove `<meta name="robots" content="noindex">` from `public/index.html` so Google can find the shop.

## Not in this version
New categories beyond the four, product options such as sizes or colours, discount codes, and adding other staff from the panel.

Tests: `npm install`, then `npm test` (needs Google Chrome).
