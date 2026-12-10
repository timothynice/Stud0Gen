#!/usr/bin/env python3
"""Edit a 15-second trailer from Stud0Gen outputs, a native screenshot and original titles.
Requires FFmpeg, ffprobe and Pillow. No inference or hosted service is used here.
"""
import argparse,json,subprocess
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parent.parent
REGULAR=ROOT/'Resources/Fonts/Poppins-Regular.ttf'; BOLD=ROOT/'Resources/Fonts/Poppins-SemiBold.ttf'
YELLOW='#FFFA7A'; SLATE='#1b222e'
def run(args):subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y',*map(str,args)],check=True)
def main():
 p=argparse.ArgumentParser()
 for k in ['image','video','screenshot','output']:p.add_argument('--'+k,type=Path,required=True)
 a=p.parse_args();a.output.parent.mkdir(parents=True,exist_ok=True);work=a.output.parent/'trailer-edit';work.mkdir(exist_ok=True)
 def card(name,lines,bg=None,icon=None,band=False):
  im=Image.new('RGBA',(1920,1080),bg or (0,0,0,0));d=ImageDraw.Draw(im)
  if band:d.rectangle((0,760,1920,1080),fill=(0,0,0,125))
  for words,size,x,y,color,bold in lines:d.multiline_text((x,y),words,font=ImageFont.truetype(str(BOLD if bold else REGULAR),size),fill=color,spacing=15)
  if icon:
   art=Image.open(ROOT/'Resources/Stud0Gen.iconset/icon_512x512@2x.png').convert('RGBA');art.thumbnail((icon[2],icon[2]));im.alpha_composite(art,(icon[0],icon[1]))
  path=work/(name+'.png');im.save(path);return path
 def enc(inputs,filters,duration,name):
  out=work/(name+'.mp4');filters=filters.replace('[v]', ',setsar=1,format=yuv420p[v]');run([*inputs,'-filter_complex',filters,'-map','[v]','-t',duration,'-r',30,'-an','-c:v','libx264','-threads',4,'-preset','medium','-crf',18,'-pix_fmt','yuv420p','-color_primaries','bt709','-color_trc','bt709','-colorspace','bt709','-color_range','tv',out]);return out
 opening=card('opening', [('STUDI0 / IMAGINATION, LOCAL.',24,105,350,YELLOW,False),('Stud0Gen',116,96,408,'white',True),('Your imagination.\nOn your Mac.',54,105,590,'white',False)],SLATE,(105,160,144))
 clips=[enc(['-loop',1,'-framerate',30,'-i',opening],'[0:v]fade=t=in:d=0.3[v]',2.5,'01-brand')]
 image_title=card('image-title',[('CREATED WITH STUD0GEN / FLUX.2',22,100,812,YELLOW,False),('A spark becomes something.',56,100,865,'white',True)],band=True)
 clips.append(enc(['-loop',1,'-framerate',30,'-i',a.image,'-i',image_title],"[0:v]scale=2020:1178:force_original_aspect_ratio=increase,crop=1920:1080:x='(iw-ow)/2+30*sin(t/3)':y='(ih-oh)/2'[b];[b][1:v]overlay=0:0[v]",3,'02-image'))
 motion_title=card('motion-title',[('ANIMATED LOCALLY / LTX-2.3',22,100,812,YELLOW,False),('Then it starts to move.',56,100,865,'white',True)],band=True)
 duration=float(json.loads(subprocess.check_output(['ffprobe','-v','error','-show_format','-of','json',str(a.video)]))['format']['duration'])
 clips.append(enc(['-i',a.video,'-i',motion_title],f'[0:v]setpts={3/duration}*(PTS-STARTPTS),fps=30,tpad=stop_mode=clone:stop_duration=0.1,scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080[b];[b][1:v]overlay=0:0[v]',3,'03-motion'))
 ui=card('ui-title',[('YOUR STUDIO.',24,90,225,YELLOW,False),('Images.\nVideo.\nAll local.',52,90,310,'white',True),('READY FOR AGENTS',19,90,666,YELLOW,False),('Codex + Claude\nQueue. Create. Collect.',23,90,715,'white',False)],SLATE)
 clips.append(enc(['-loop',1,'-framerate',30,'-i',ui,'-loop',1,'-framerate',30,'-i',a.screenshot],'[1:v]crop=iw:ih-48:0:48,scale=1390:910:force_original_aspect_ratio=decrease[ui];[0:v][ui]overlay=x=500:y=(H-h)/2[v]',4,'04-workspace'))
 end=card('end',[('Stud0Gen',100,260,222,'white',True),('Make room for your next idea.',50,100,440,'white',False),('stud0gen.vercel.app',32,100,580,YELLOW,False),('By Timothy Nice / A Studi0 app',22,100,886,'white',False)],SLATE,(100,230,116))
 clips.append(enc(['-loop',1,'-framerate',30,'-i',end],'[0:v]fade=t=out:st=2.15:d=0.35[v]',2.5,'05-end'))
 playlist=work/'segments.txt';playlist.write_text(''.join("file '"+str(c.resolve())+"'\n" for c in clips))
 visual=work/'visual.mp4';run(['-f','concat','-safe',0,'-i',playlist,'-c','copy',visual])
 info=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-of','json',str(a.video)]))
 has_audio=any(s['codec_type']=='audio' for s in info['streams'])
 if has_audio:
  run(['-i',visual,'-stream_loop',-1,'-i',a.video,'-filter_complex','[1:a]volume=0.24,afade=t=in:d=0.5,afade=t=out:st=14:d=1,alimiter=limit=0.8[a]','-map','0:v:0','-map','[a]','-t',15,'-c:v','copy','-c:a','aac','-b:a','192k','-ar',48000,'-movflags','+faststart',a.output])
 else:run(['-i',visual,'-f','lavfi','-i','anullsrc=r=48000:cl=stereo','-t',15,'-map','0:v','-map','1:a','-c:v','copy','-c:a','aac','-movflags','+faststart',a.output])
 receipt={'duration':15,'fps':30,'dimensions':[1920,1080],'image':str(a.image.resolve()),'video':str(a.video.resolve()),'screenshot':str(a.screenshot.resolve()),'audio':'Quiet derivative of LTX ambience; original source retained' if has_audio else 'Silent','edit':'2.5s brand / 3s image / 3s slowed motion / 4s native UI / 2.5s end'}
 (a.output.parent/'trailer-edit-receipt.json').write_text(json.dumps(receipt,indent=2)+'\n');print(a.output)
if __name__=='__main__':main()
