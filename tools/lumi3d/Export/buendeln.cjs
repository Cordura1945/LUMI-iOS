const fs=require('node:fs'),path=require('node:path');
for(const [folder,file] of [['','Lumi.html'],['Studio','Lumi-Studio.html']]){
 const dst=path.join(__dirname,'..',folder),read=n=>fs.readFileSync(path.join(dst,'Quelle',n),'utf8');
 const html=read('index.html').replaceAll('?v=8','')
  .replace('<link rel="stylesheet" href="style.css">',()=>'<style>'+read('style.css')+'</style>')
  .replace(/<script src="([a-z.]+)"><\/script>/g,(_,n)=>'<script>\n'+read(n)+'\n</script>')
  .replace('<body>',()=>'<body>\n<!--\n'+read('LICENSE-THREE')+'\n-->');
 if(html.includes('<script src')||html.includes('rel="stylesheet"')||html.split('<script>').length!==5)throw new Error('Unvollständig: '+file);
 fs.writeFileSync(path.join(dst,file),html)
}
