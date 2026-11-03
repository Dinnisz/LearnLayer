import numpy as np, onnxruntime as ort, time
from PIL import Image
sess=ort.InferenceSession(__import__('os').environ.get('MFD_ONNX','/tmp/lo/models/mfd/pix2text-mfd-1.5.onnx'),providers=['CPUExecutionProvider'])
def letterbox(im,size):
    w,h=im.size; r=size/max(w,h); nw,nh=int(round(w*r)),int(round(h*r))
    nw32=(nw+31)//32*32; nh32=(nh+31)//32*32
    bg=Image.new('RGB',(nw32,nh32),(114,114,114)); bg.paste(im.resize((nw,nh),Image.BICUBIC),(0,0)); return bg,r
def nms(b,s,thr):
    idx=np.argsort(-s); keep=[]
    while len(idx):
        i=idx[0]; keep.append(i)
        if len(idx)==1: break
        r=idx[1:]
        xx1=np.maximum(b[i,0],b[r,0]);yy1=np.maximum(b[i,1],b[r,1]);xx2=np.minimum(b[i,2],b[r,2]);yy2=np.minimum(b[i,3],b[r,3])
        inter=np.clip(xx2-xx1,0,None)*np.clip(yy2-yy1,0,None)
        a=(b[i,2]-b[i,0])*(b[i,3]-b[i,1]);a2=(b[r,2]-b[r,0])*(b[r,3]-b[r,1])
        idx=r[inter/(a+a2-inter+1e-9)<thr]
    return keep
def detect(im,size=768,conf=0.25):
    im=im.convert('RGB'); lb,r=letterbox(im,size)
    x=np.asarray(lb).astype('float32')/255; x=x.transpose(2,0,1)[None]
    out=sess.run(None,{'images':x})[0][0].T  # N,6
    boxes=out[:,:4]; sc=out[:,4:]; cls=sc.argmax(1); s=sc.max(1); m=s>conf
    boxes,s,cls=boxes[m],s[m],cls[m]
    xyxy=np.stack([boxes[:,0]-boxes[:,2]/2,boxes[:,1]-boxes[:,3]/2,boxes[:,0]+boxes[:,2]/2,boxes[:,1]+boxes[:,3]/2],1)
    keep=nms(xyxy,s,0.45)
    res=[]
    for k in keep:
        b=xyxy[k]/r; b=[max(0,b[0]),max(0,b[1]),min(im.size[0],b[2]),min(im.size[1],b[3])]
        res.append((b,int(cls[k]),float(s[k])))
    return sorted(res,key=lambda t:(t[0][1],t[0][0]))
if __name__=='__main__':
    import sys,glob
    from PIL import ImageDraw
    for f in sys.argv[1:]:
        im=Image.open(f).convert('RGB'); t=time.time(); d=detect(im); dt=time.time()-t
        d2=ImageDraw.Draw(im)
        for b,c,s in d: d2.rectangle(b,outline=(255,0,0) if c==0 else (0,160,0),width=3)
        im.save('/tmp/lo/mfd_'+f.split('/')[-1].rsplit('.',1)[0]+'.png')
        print(f,len(d),f'{dt*1000:.0f}ms',[(c,round(s,2)) for b,c,s in d])
