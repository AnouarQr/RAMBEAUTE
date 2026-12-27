# How RAM BEAUTÉ is built

## Parts
```
Customer's phone ──> Vercel: pages and photos (public/)
                 └─> Vercel: /api/catalog, /api/orders ──(secret key)──> Supabase (Postgres)
Owner's /admin ───> Supabase directly, signed in ──(row rules decide)──> same database, photo storage
/api/orders ──> Telegram alert (optional)
```
No framework and no build step: the files in `public/` are what the browser runs. The server functions run in Paris (`cdg1` in `vercel.json`), to be near a database in Europe. If the Supabase project is ever moved, change that region too.

## Database
| Table | Holds |
|---|---|
| `products` | names, prices, stock (empty = not counted), photos, details |
| `cities` | delivery cities and prices (empty = confirmed by phone) |
| `settings` | one row: WhatsApp number, texts, category names |
| `orders` | customer, a copy of the items **with the price at that moment**, fee, total, status |
| `reviews` | one per product of a delivered order; the owner shows, hides or deletes, never edits |
| `order_events` | when each order changed status, and where a parcel has reached |
| `owners` | who may use `/admin` |

Rules the database enforces, whatever the browser sends:
- Names, prices, stock and delivery come from the tables. The shop sends only product ids and quantities.
- One request key gives one order, so a double tap or a retry makes no duplicate.
- Status changes only through `set_status`. Confirming takes stock, cancelling returns it, and the last piece cannot be sold twice.

**Indexes:** orders by date, by status and date, by phone and date, by connection and date; events by order. Measured with 50,000 orders on a development computer: lists 4 ms, searches and statistics under 200 ms. More indexes would slow down writing without a visible gain at this size.

## API
| Address | Answers |
|---|---|
| `GET /api/catalog` | 200; 502 database unreachable; 503 not configured |
| `POST /api/orders` | 201 created; 200 already received; 400 invalid; 403 other website; 409 `sold_out`; 415 wrong type; 429 too many (with `Retry-After`); 502; 503 |
| `POST /api/track` | 200; 400; 403; 404 number and phone do not match an order; 415; 502; 503 |
| `GET /api/reviews?product=` | approved reviews of a product |
| `POST /api/reviews` | 201; 400; 403; 404 no such order or product; 409 not delivered, or already reviewed; 415; 502; 503 |
| `GET /p/<id>`, `/fr/p/<id>` | the shop with that product's name, price and photo for link previews |
| `GET /p/<id>/photo.jpg` | the preview picture, 1200 × 630 |
| `GET /sitemap.xml` | product pages for Google |
| `GET /api/config` | public values the sign-in page needs |

Errors are always `{"error":"code"}`.

## Caching
| What | How long |
|---|---|
| Fonts | one year |
| Photos in `public/img` | one day, then refreshed in the background. Give a changed photo a **new file name** |
| Uploaded photos | one year (each has a unique name) |
| Catalogue | 10 seconds at the host, then refreshed in the background; served for up to a day if the database is down |
| Pages and scripts | checked on every visit, so updates appear at once |
| Orders, sign-in | never |

An open shop page also refreshes itself when the customer returns to it.

## Security (OWASP Top 10, 2021)
| Risk | What protects the shop |
|---|---|
| 1. Access control | Row rules on every table; visitors have no direct access; only people in `owners` see data |
| 2. Cryptography | HTTPS only (HSTS); passwords handled by Supabase; connection addresses stored as keyed hashes |
| 3. Injection | Database calls use parameters; text is escaped or cleaned before display; scripts only from this site (CSP); Excel formulas neutralised |
| 4. Insecure design | Prices, stock and totals computed in the database; 20 orders an hour per connection, 5 per phone |
| 5. Configuration | Security headers on every page; public sign-up closed; `.env` files not in Git |
| 6. Old components | The live site uses no outside packages |
| 7. Authentication | Supabase sign-in with its own attempt limits; short sessions renewed one tab at a time |
| 8. Integrity | No scripts from other websites; orders refused from other websites |
| 9. Logging | Failed saves appear in Vercel > Logs; every status change is dated |
| 10. Server-side requests | The server contacts only Supabase and Telegram |

**Keys:** `SUPABASE_SECRET_KEY` bypasses every rule. It lives only in Vercel and `.env.local`. If it leaks, replace it in Supabase, then in Vercel, and redeploy.

## Limits to know
- One owner role: everyone in `owners` can do everything.
- The whole catalogue is sent at once: about 330 KB before compression for 2,000 products. Beyond a few thousand, load it by category.
- Check that the Supabase plan includes backups and does not pause unused projects before real customers arrive.
