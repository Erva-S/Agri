const path=require('node:path')
// Runtime environment takes precedence, then local credentials, then shared defaults.
require('dotenv').config({
  quiet:true,
  path:['.env.local','.env'].map(file=>path.join(__dirname,file))
})
