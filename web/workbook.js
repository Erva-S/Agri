// A single worksheet of literal strings. Uncompressed ZIP entries keep reports local.
function workbook(rows){
 const bytes=s=>new TextEncoder().encode(s)
 const xml=s=>String(s).replace(/[\x00-\x08\x0b\x0c\x0e-\x1f]/g,'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')
 const ns='http://schemas.openxmlformats.org/'
 const rel=ns+'officeDocument/2006/relationships'
 const main=ns+'spreadsheetml/2006/main'
 const relations=(type,target)=>'<Relationships xmlns="'+ns+'package/2006/relationships"><Relationship Id="rId1" Type="'+rel+'/'+type+'" Target="'+target+'"/></Relationships>'
 const files={
  '[Content_Types].xml':'<Types xmlns="'+ns+'package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>',
  '_rels/.rels':relations('officeDocument','xl/workbook.xml'),
  'xl/workbook.xml':'<workbook xmlns="'+main+'" xmlns:r="'+rel+'"><sheets><sheet name="Dharti" sheetId="1" r:id="rId1"/></sheets></workbook>',
  'xl/_rels/workbook.xml.rels':relations('worksheet','worksheets/sheet1.xml'),
  'xl/worksheets/sheet1.xml':'<worksheet xmlns="'+main+'"><cols><col min="1" max="32" width="24" customWidth="1"/></cols><sheetData>'+rows.map(row=>'<row>'+row.map(x=>'<c t="inlineStr"><is><t>'+xml(x)+'</t></is></c>').join('')+'</row>').join('')+'</sheetData></worksheet>'
 }
 const short=x=>[x&255,(x>>>8)&255],long=x=>[...short(x),...short(x>>>16)]
 const body=[],directory=[]
 let offset=0
 for(const [file,content] of Object.entries(files)){
  const name=bytes(file),data=bytes(content)
  let crc=-1
  for(const n of data){
   crc^=n
   for(let i=0;i<8;i++)crc=(crc>>>1)^((crc&1)?0xedb88320:0)
  }
  const common=[20,0,0,0,0,0,0,0,33,0,...long(~crc),...long(data.length),...long(data.length),...short(name.length),0,0]
  body.push(new Uint8Array([80,75,3,4,...common,...name]),data)
  directory.push(80,75,1,2,20,0,...common,...Array(10).fill(0),...long(offset),...name)
  offset+=30+name.length+data.length
 }
 const n=Object.keys(files).length
 return new Blob([...body,new Uint8Array(directory),new Uint8Array([80,75,5,6,0,0,0,0,...short(n),...short(n),...long(directory.length),...long(offset),0,0])],{type:'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'})
}
$('#xlsx').onclick=()=>{
 const rows=[...document.querySelectorAll('.card,h2,tr:not(.example tr)')].map(r=>[...(r.cells||[r])].map(c=>c.textContent))
 const a=document.createElement('a')
 a.href=URL.createObjectURL(workbook(rows))
 a.download='Dharti-'+tab+'.xlsx'
 a.click()
 setTimeout(()=>URL.revokeObjectURL(a.href),2000)
}
