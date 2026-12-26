const path = require('node:path')
const { DatabaseSync } = require('node:sqlite')
require('dotenv').config({ quiet: true, path: path.join(__dirname, '.env') })
const openRegistrations = require('./registrations')

async function main() {
  const sqliteFile = process.argv[2] || path.join(__dirname, 'registrations.sqlite')
  const sqlite = new DatabaseSync(sqliteFile, { readOnly: true })
  const rows = sqlite
    .prepare('SELECT call_sid, phone, name, village, language, aadhaar_last4 FROM registrations')
    .all()
  sqlite.close()

  const store = openRegistrations(process.env)
  let migrated = 0
  for (const r of rows) {
    await store.save(r.call_sid, r.phone, r.name, r.village, r.language, r.aadhaar_last4)
    migrated++
  }
  await store.close()
  console.log(`Migrated ${migrated} registration row(s) from ${sqliteFile} to Supabase.`)
}

main().catch((err) => {
  console.error('Migration failed:', err.message)
  process.exit(1)
})
