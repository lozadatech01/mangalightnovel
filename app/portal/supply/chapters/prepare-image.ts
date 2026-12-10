const limit=768*1024;
// The backend accepts a single bounded PNG/JPEG/WebP page. Optimize oversized images locally, then let the author review the result.
export async function prepareImage(file:File):Promise<{file:File;optimized:boolean}>{
 if(!/\.(png|jpe?g|webp)$/i.test(file.name)&&!["image/png","image/jpeg","image/webp"].includes(file.type))throw Error("Choose a PNG, JPEG or WebP image.");
 if(!file.size||file.size>15*1024*1024)throw Error("Choose an image smaller than 15 MB.");
 const image=await createImageBitmap(file);
 try{
  if(file.size<=limit&&image.width*image.height<=16000000)return {file,optimized:false};
  let scale=Math.min(1,2400/Math.max(image.width,image.height),Math.sqrt(16000000/(image.width*image.height)));
  const canvas=document.createElement("canvas");const ctx=canvas.getContext("2d");if(!ctx)throw Error("Image preparation is unavailable.");
  for(let i=0;i<6;i++){
   canvas.width=Math.max(1,Math.floor(image.width*scale));canvas.height=Math.max(1,Math.floor(image.height*scale));
   ctx.fillStyle="#fff";ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(image,0,0,canvas.width,canvas.height);
   for(const quality of [.9,.82,.74]){
    const blob=await new Promise<Blob|null>(resolve=>canvas.toBlob(resolve,"image/webp",quality));
    if(blob&&blob.type==="image/webp"&&blob.size<=limit)return {file:new File([blob],file.name.replace(/\.[^.]+$/,"")+".webp",{type:"image/webp"}),optimized:true};
   }
   scale*=.8;
  }
  throw Error("This image could not be prepared within the upload limit. Try a smaller image.");
 }finally{image.close();}
}
