window.files=JSON.parse(window.blocks.join(""));window.blocks=[];
window.fetch=async path=>{
 const key=String(path).replace(/^\.\//,'');
 if(!files[key])throw Error(key);
 return new Response(Uint8Array.from(atob(files[key]),c=>c.charCodeAt(0)))
}
