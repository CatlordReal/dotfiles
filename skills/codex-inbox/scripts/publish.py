#!/usr/bin/env python3
"""Idempotent, private event publishing; no provider API key required."""
import argparse,base64,struct,zlib,json,os,sys,time,uuid,urllib.request,urllib.error,tempfile
from pathlib import Path

def image_type(data):
    # Check container structure and dimensions before serving to image decoders.
    try:
        mime=None; width=height=0
        if data.startswith(b'\x89PNG\r\n\x1a\n'):
            pos=8; chunks=[]
            while pos+12<=len(data):
                size=int.from_bytes(data[pos:pos+4],'big'); end=pos+12+size
                if end>len(data):return None
                kind=data[pos+4:pos+8]; payload=data[pos+8:pos+8+size]
                if zlib.crc32(kind+payload)&0xffffffff != int.from_bytes(data[end-4:end],'big'):return None
                chunks.append(kind)
                if len(chunks)==1:
                    if kind!=b'IHDR' or size!=13:return None
                    width,height=struct.unpack('>II',payload[:8])
                pos=end
                if kind==b'IEND':break
            if pos!=len(data) or not chunks or chunks[-1]!=b'IEND' or b'IDAT' not in chunks:return None
            mime='image/png'
        elif data.startswith((b'GIF87a',b'GIF89a')):
            if len(data)<14 or data[-1:]!=b';':return None
            width,height=struct.unpack('<HH',data[6:10]); mime='image/gif'
        elif data.startswith(b'\xff\xd8'):
            if not data.endswith(b'\xff\xd9'):return None
            pos=2
            while pos+4<=len(data):
                if data[pos]!=255:return None
                while pos<len(data) and data[pos]==255:pos+=1
                if pos>=len(data):return None
                marker=data[pos];pos+=1
                if marker in (0xd8,0xd9) or 0xd0<=marker<=0xd7:continue
                if pos+2>len(data):return None
                size=int.from_bytes(data[pos:pos+2],'big')
                if size<2 or pos+size>len(data):return None
                if marker in (0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf):
                    if size<8:return None
                    height,width=struct.unpack('>HH',data[pos+3:pos+7])
                if marker==0xda:break
                pos+=size
            mime='image/jpeg'
        elif len(data)>=30 and data[:4]==b'RIFF' and data[8:12]==b'WEBP':
            if int.from_bytes(data[4:8],'little')+8!=len(data):return None
            kind=data[12:16]; size=int.from_bytes(data[16:20],'little')
            if 20+size+(size%2)>len(data):return None
            if kind==b'VP8X' and size>=10:
                width=1+int.from_bytes(data[24:27],'little');height=1+int.from_bytes(data[27:30],'little')
            elif kind==b'VP8L' and size>=5 and data[20]==0x2f:
                bits=int.from_bytes(data[21:25],'little');width=(bits&0x3fff)+1;height=((bits>>14)&0x3fff)+1
            elif kind==b'VP8 ' and size>=10 and data[23:26]==b'\x9d\x01\x2a':
                width=int.from_bytes(data[26:28],'little')&0x3fff;height=int.from_bytes(data[28:30],'little')&0x3fff
            mime='image/webp'
        if not width or not height or width>16384 or height>16384 or width*height>40000000:return None
        return mime
    except (ValueError,struct.error,OverflowError):return None

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs): return None



STALE_FINAL = 'Final completion predates or lacks timestamp for current activity'


def archive_rejected(path, raw):
 """Retain exact queued bytes under the same ID before removing the queue entry."""
 archive=path.parent/'rejected'
 archive.mkdir(mode=0o700,exist_ok=True)
 os.chmod(archive,0o700)
 target=archive/path.name
 fd,temp=tempfile.mkstemp(prefix='.pending-',dir=archive)
 try:
  with os.fdopen(fd,'wb') as f:
   f.write(raw);f.flush();os.fsync(f.fileno())
  try:os.link(temp,target)
  except FileExistsError:
   if target.read_bytes()!=raw:raise ValueError('Rejected archive ID conflict')
  os.chmod(target,0o600)
  directory=os.open(archive,os.O_RDONLY)
  try:os.fsync(directory)
  finally:os.close(directory)
  path.unlink()
 finally:
  os.unlink(temp)


def deliver(path,config):
 """Return delivered, rejected, not_applied, or pending without exposing payloads."""
 try:
  raw=path.read_bytes();event=json.loads(raw);endpoint=event.pop('_endpoint','events')
  if endpoint not in ('events','status'):raise ValueError('Invalid queued endpoint')
  payload=dict(event)
  if endpoint=='status':payload.pop('id',None)
  request=urllib.request.Request(config['url'].rstrip('/')+'/api/inbox/'+endpoint,data=json.dumps(payload).encode(),headers={'Authorization':'Bearer '+config['agentToken'],'Content-Type':'application/json'})
  try:
   with urllib.request.build_opener(NoRedirect()).open(request,timeout=10) as response:
    if response.status!=200:raise ValueError('Rejected')
    result=json.loads(response.read())
  except urllib.error.HTTPError as exc:
   if exc.code==400 and endpoint=='events' and event.get('kind')=='success' and event.get('lifecycle')=='done':
    try:reason=json.loads(exc.read()).get('error')
    except (ValueError,AttributeError):reason=None
    if reason==STALE_FINAL:
     archive_rejected(path,raw)
     return 'rejected'
   raise
  if (endpoint=='status' or (event.get('kind')=='progress' and not event.get('report',False))) and result.get('accepted') is not True:return 'not_applied'
  path.unlink()
  return 'delivered'
 except Exception:
  return 'pending'


def main():
 p=argparse.ArgumentParser();p.add_argument('kind',nargs='?',choices=['success','blocker','input','optional','progress','status','message']);p.add_argument('summary',nargs='?');p.add_argument('--body',default='');p.add_argument('--preview');p.add_argument('--title');p.add_argument('--flush',action='store_true');p.add_argument('--resolve');p.add_argument('--done',action='store_true');p.add_argument('--accept-decline',action='store_true');p.add_argument('--report',action='store_true');p.add_argument('--image',action='append',default=[],metavar='PATH');args=p.parse_args()
 if args.report and args.kind!='progress':p.error('--report requires progress')
 if args.done and args.kind!='success':p.error('--done requires success')
 if args.kind=='success' and not args.done:p.error('success requires --done')
 if args.accept_decline and args.kind not in ('input','optional'):p.error('--accept-decline requires input or optional')
 if args.preview is not None and not args.kind:p.error('--preview requires an event kind')
 if args.image and (not args.kind or args.kind=='status' or (args.kind=='progress' and not args.report)):p.error('--image requires a retained event')
 if len(args.image)>3:p.error('Maximum 3 images')
 images=[]
 for filename in args.image:
  path=Path(filename)
  try:
   with path.open('rb') as source:raw=source.read(3*1024*1024+1)
  except OSError as exc:p.error(f'Cannot read image: {exc.strerror}')
  mime=image_type(raw)
  if not mime or len(raw)>3*1024*1024:p.error('Images must be PNG, JPEG, GIF, or WebP, at most 3 MiB each')
  if path.name in ('','.','..') or any(ord(c)<32 or ord(c)==127 or c=='\\' for c in path.name):p.error('Invalid image name')
  images.append(dict(name=path.name,mimeType=mime,data=base64.b64encode(raw).decode('ascii')))
 config_path=Path(os.environ.get('CODEX_INBOX_CONFIG',str(Path.home()/'.config/codex-inbox/agent.json')))
 if not config_path.is_file():raise SystemExit('Inbox unavailable: host configuration missing; continue in original chat.')
 if config_path.stat().st_mode&0o077:raise SystemExit('Inbox configuration must be mode 0600.')
 config=json.loads(config_path.read_text());spool=config_path.parent/'outbox';spool.mkdir(mode=0o700,exist_ok=True)
 if args.resolve:
  request=urllib.request.Request(config['url'].rstrip('/')+'/api/inbox/events/'+str(uuid.UUID(args.resolve))+'/resolve',data=b'{}',headers={'Authorization':'Bearer '+config['agentToken'],'Content-Type':'application/json'})
  with urllib.request.build_opener(NoRedirect()).open(request,timeout=10) as response:
   if response.status!=200:raise SystemExit('Request resolution rejected')
  print('Inbox request resolved.');return
 if args.kind:
  chat=os.environ.get('CODEX_THREAD_ID')
  if not chat:raise SystemExit('CODEX_THREAD_ID unavailable; refusing to guess chat.')
  if not args.summary:raise SystemExit('Summary required.')
  if not args.summary.strip():raise SystemExit('Summary required.')
  if args.preview is not None and (not args.preview.strip() or len(args.preview.strip())>60):raise SystemExit('Preview must be 1–60 characters.')
  status=args.kind=='status' or (args.kind=='progress' and not args.report)
  if status:
   if args.kind=='status' and args.body: p.error('Status does not accept --body')
   summary=(args.preview or args.summary).strip()
   if len(summary)>60:raise SystemExit('Status must be 1–60 characters; provide --preview for a shorter status.')
   event=dict(id=str(uuid.uuid4()),chatId=chat,hostId=config['hostId'],summary=summary,reportedAt=time.time(),_endpoint='status')
  else:
   event=dict(id=str(uuid.uuid4()),chatId=chat,hostId=config['hostId'],kind=args.kind,summary=args.summary,body=args.body)
   if images:event['images']=images
   if args.preview is not None:event['preview']=args.preview.strip()
   if args.accept_decline:event['responseType']='accept-decline'
   if args.done:event['lifecycle']='done';event['reportedAt']=time.time()
   if args.report:event['report']=True
  if args.title:event['title']=args.title
  target=spool/(event['id']+'.json')
  with open(target,'x',opener=lambda path,flags:os.open(path,flags,0o600)) as f:json.dump(event,f)
 elif not args.flush: p.error('Provide a kind and summary or --flush')
 counts={'delivered':0,'rejected':0,'not_applied':0,'pending':0}
 current=None
 for path in sorted(spool.glob('*.json')):
  result=deliver(path,config);counts[result]+=1
  if args.kind and path==target:current=result
 backlog=f"{counts['pending']} pending, {counts['not_applied']} not applied, {counts['rejected']} stale final(s) retained privately"
 if args.kind:
  if current!='delivered':
   raise SystemExit(f'Inbox current operation {current or "pending"}; {backlog}; continue in original chat.')
  print(f'Inbox delivered: {target.stem}. Backlog: {backlog}.')
 elif counts['pending'] or counts['not_applied']:
  raise SystemExit(f'Inbox flush incomplete: {backlog}; continue in original chat.')
 else:print(f'Inbox flush complete: {counts["delivered"]} delivered; {backlog}.')
if __name__=='__main__':main()
