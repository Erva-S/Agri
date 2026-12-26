const {DatabaseSync}=require('node:sqlite')
const path=require('node:path')

function openRegistrations(file=path.join(__dirname,'registrations.sqlite')) {
  const db=new DatabaseSync(file)
  db.exec(`CREATE TABLE IF NOT EXISTS registrations (
    call_sid TEXT PRIMARY KEY, phone TEXT NOT NULL, name TEXT NOT NULL,
    village TEXT NOT NULL, language TEXT NOT NULL,
    aadhaar_last4 TEXT CHECK(aadhaar_last4 GLOB '[0-9][0-9][0-9][0-9]'),
    registered_utc TEXT DEFAULT CURRENT_TIMESTAMP
  )`)
  const insert=db.prepare(`INSERT INTO registrations
    (call_sid,phone,name,village,language,aadhaar_last4) VALUES (?,?,?,?,?,?)
    ON CONFLICT(call_sid) DO NOTHING`)
  return {
    connection:db,
    save:(id,phone,name,village,language,last4)=>insert.run(id,phone,name,village,language,last4),
    list:()=>db.prepare('SELECT registered_utc,name,village,language,phone,aadhaar_last4 FROM registrations ORDER BY rowid DESC').all(),
    close:()=>db.close()
  }
}
module.exports=openRegistrations
if(require.main===module){
  const db=openRegistrations()
  console.table(db.list())
  db.close()
}
