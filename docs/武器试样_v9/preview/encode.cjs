const fs=require('fs'),path=require('path'),cp=require('child_process')
const root=__dirname,ff=process.env.FFMPEG,dest=process.env.DEST
const all=[], titles=['开山斧卫','风暴大萨满','冥河执灯者'], units=['O84','O15','U84'],accents=['ff9949','9aaeff','69efd0']
const run=(cmd)=>{let r=cp.spawnSync(ff,['-v','error','-y',...cmd],{cwd:process.env.WINDIR+'/Fonts',encoding:'utf8'});if(r.status)throw Error(r.stderr);if(r.stderr)console.log(r.stderr.slice(0,200))}
const opts=['-an','-c:v','libx264','-preset','veryfast','-crf','16','-pix_fmt','yuv420p','-movflags','+faststart']
const abs=(s)=>path.join(dest,s)
for(let i=0;i<3;i++){
 const u=units[i]
 for(const mode of ['hero','original','high','before']){
  let f=abs(u+'_'+mode+'.mp4')
  const jpg=path.join(root,u+'_'+mode,'%04d.jpg')
  run(['-framerate','60','-i',jpg,...opts,f])
 }
 for(const [mode,rate,title] of [['hero',60,'原速'],['hero',30,'半速分解'],['high',45,'56°  俯视']]){
  const f=path.join(root,u+'_'+rate+'.mp4')
  const src=path.join(root,u+'_'+mode,'%04d.jpg')
  const color='0x'+accents[i]
  const vf=[
   'fps=60','drawbox=x=42:y=35:w=4:h=50:color='+color+':t=fill',
   "drawtext=fontfile=msyhbd.ttc:text='"+u+"':x=61:y=33:fontsize=16:fontcolor="+color,
   "drawtext=fontfile=msyhbd.ttc:text='"+titles[i]+"':x=59:y=54:fontsize=27:fontcolor=0xf1f4fa:shadowx=1:shadowy=1:shadowcolor=black@0.55",
   "drawtext=fontfile=msyh.ttc:text='"+title+"':x=w-tw-46:y=46:fontsize=21:fontcolor=0xe9edf8:shadowx=1:shadowy=1:shadowcolor=black@0.55",
  ]
  run(['-framerate',String(rate),'-i',src,'-vf',vf.join(','),...opts,f])
  all.push("file '"+path.basename(f)+"'")
 }
 console.log(u,'done')
}
fs.writeFileSync(path.join(root,'clips.txt'),all.join('\n'))
run(['-f','concat','-safe','0','-i',path.join(root,'clips.txt'),'-c','copy','-movflags','+faststart',abs('三兵种攻击演示.mp4')])
console.log('done')
