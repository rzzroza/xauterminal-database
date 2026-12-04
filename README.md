# XAU//TERM Database

Private repository for the XAU//TERM MySQL/TiDB schema and Drizzle migrations. Application code remains in [`rzzroza/xauterminal`](https://github.com/rzzroza/xauterminal); this repository is the controlled source for database changes.

## Layout

- `drizzle/schema.ts` — table definitions and inferred database types.
- `drizzle/*.sql` — ordered migrations.
- `drizzle/meta/` — Drizzle migration snapshots.
- `drizzle.config.ts` — MySQL/TiDB Drizzle configuration.

## Commands

```bash
pnpm install --frozen-lockfile
cp .env.example .env
# Set DATABASE_URL in .env, then:
pnpm check
pnpm generate
pnpm migrate
```

Do not put database credentials, broker credentials, or production dumps in Git. Run migrations from a controlled environment with a least-privilege database user and a backup/rollback plan.
