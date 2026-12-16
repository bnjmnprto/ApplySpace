import AppKit
let size:CGFloat=1024,out=CommandLine.arguments.count>1 ? CommandLine.arguments[1]:"Vocantum-1024.png"
let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1024,pixelsHigh:1024,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep);let ctx=NSGraphicsContext.current!.cgContext
let body=CGRect(x:96,y:96,width:832,height:832),path=CGPath(roundedRect:body,cornerWidth:190,cornerHeight:190,transform:nil)
ctx.setShadow(offset:CGSize(width:0,height:-10),blur:25,color:NSColor.black.withAlphaComponent(0.35).cgColor);ctx.addPath(path);ctx.setFillColor(NSColor.black.cgColor);ctx.fillPath();ctx.setShadow(offset:.zero,blur:0)
ctx.saveGState();ctx.addPath(path);ctx.clip()
let cs=CGColorSpaceCreateDeviceRGB(),gradient=CGGradient(colorsSpace:cs,colors:[NSColor(srgbRed:0.11,green:0.20,blue:0.39,alpha:1).cgColor,NSColor(srgbRed:0.025,green:0.045,blue:0.10,alpha:1).cgColor] as CFArray,locations:[0,1])!
ctx.drawLinearGradient(gradient,start:CGPoint(x:210,y:925),end:CGPoint(x:750,y:100),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation]);ctx.restoreGState();ctx.addPath(path);ctx.setStrokeColor(NSColor(srgbRed:0.25,green:0.44,blue:0.73,alpha:0.65).cgColor);ctx.setLineWidth(6);ctx.strokePath()
let marks:[([(CGFloat,CGFloat)],NSColor)]=[([(12,25),(40,53),(69,25)],NSColor(srgbRed:0.30,green:0.47,blue:0.89,alpha:1)),([(31,25),(61,71),(106,25)],NSColor(srgbRed:0.36,green:0.56,blue:0.96,alpha:1)),([(52,25),(100,89),(116,73),(116,25)],NSColor(srgbRed:0.55,green:0.80,blue:1,alpha:1)),([(12,25),(116,25)],NSColor(srgbRed:0.40,green:0.65,blue:1,alpha:1))]
for(points,color) in marks {ctx.beginPath();for(i,v) in points.enumerated(){let p=CGPoint(x:155+v.0*5.6,y:162+v.1*5.6);if i==0 {ctx.move(to:p)} else {ctx.addLine(to:p)}};ctx.setStrokeColor(color.cgColor);ctx.setLineWidth(24);ctx.setLineJoin(.miter);ctx.setLineCap(.butt);ctx.strokePath()}
NSGraphicsContext.restoreGraphicsState();try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:out));print(out)
