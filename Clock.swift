import AppKit

let defaultSide: CGFloat = 276
let minSide: CGFloat = 132
let maxSide: CGFloat = 540
func clockSize(_ requested:CGFloat)->CGFloat { max(minSide,min(maxSide,requested)) }
func dateFit(_ size:CGSize,in rect:CGRect,zoom:CGFloat)->CGFloat {
    guard size.width>0,size.height>0,zoom>0 else{return 1}
    return min(1,rect.width/(size.width*zoom),rect.height/(size.height*zoom))
}
struct Face: Decodable {
    let name:String
    let file:String
    let reference:String?
    let url:String?
    let day:[Double]?
    let date:[Double]?
    let bright:Bool
    let metal:String
    let group:String?
}
let classics:[Face] = zip(
    ["Slate & Green Roman","Mint Green","Bright Blue","Bright Black","Black Diamond","Silver Sunburst","White Roman","Champagne"],
    ["dial-resized","mint-green","bright-blue","bright-black","black-diamond","silver-sunburst","white-roman","champagne"]
).enumerated().map { i,v in Face(name:v.0,file:v.1+".png",reference:nil,url:nil,day:nil,date:[168,108,24.4,17],bright:i>=5,metal:i==7 ? "yellow" : "silver",group:nil) }
let premium:[Face] = {
    guard let url=Bundle.main.url(forResource:"premium-faces",withExtension:"json"),
          let data=try? Data(contentsOf:url),
          let records=try? JSONDecoder().decode([Face].self,from:data) else {return []}
    return records
}()
let faces=classics+premium
let names=faces.map(\.name)
let defaults = UserDefaults.standard
let cyclopsRim=Bundle.main.url(forResource:"CyclopsRim",withExtension:"png").flatMap(NSImage.init(contentsOf:))
let cyclopsWheel=Bundle.main.url(forResource:"CyclopsWheel",withExtension:"png").flatMap(NSImage.init(contentsOf:))
struct RefractedLens:Decodable {
    let width:CGFloat,height:CGFloat,paperWidth:CGFloat,paperHeight:CGFloat,file:String
    func image()->NSImage? {
        Bundle.main.url(forResource:file,withExtension:nil,subdirectory:"refracted").flatMap(NSImage.init(contentsOf:))
    }
}
let refraction:[String:RefractedLens] = {
    guard let u=Bundle.main.url(forResource:"refraction",withExtension:"json"),let data=try? Data(contentsOf:u) else{return [:]}
    return (try? JSONDecoder().decode([String:RefractedLens].self,from:data)) ?? [:]
}()

func faceURL(_ face:Face)->URL? { Bundle.main.url(forResource:face.file,withExtension:nil) }
func faceRect(_ v:[Double]?)->CGRect? {
    guard let a=v, a.count==4,a.allSatisfy(\.isFinite),
          a[2]>0,a[3]>0,a[0]-a[2]/2>=0,a[1]-a[3]/2>=0,a[0]+a[2]/2<=216,a[1]+a[3]/2<=216 else {return nil}
    return CGRect(x:a[0]-a[2]/2,y:a[1]-a[3]/2,width:a[2],height:a[3])
}
func savedDial()->Int {
    if let k=defaults.string(forKey:"dial-file"), let i=faces.firstIndex(where:{$0.file==k}) { return i }
    return max(0,min(faces.count-1,defaults.integer(forKey:"dial")))
}
func weekdayLayout(_ letters:[NSString],in day:CGRect) -> (attributes:[NSAttributedString.Key:Any],sizes:[CGSize],horizontal:CGFloat,tracking:CGFloat,total:CGFloat) {
    let p=min(day.height*1.02,day.width*0.173)
    let attrs:[NSAttributedString.Key:Any]=[
        .font:NSFont.systemFont(ofSize:p,weight:.medium),
        .foregroundColor:NSColor(calibratedWhite:0.055,alpha:1)]
    let sizes=letters.map{$0.size(withAttributes:attrs)}
    let natural=sizes.reduce(0){$0+$1.width}
    let gaps=CGFloat(max(1,letters.count-1))
    let target=day.width*0.78
    let tracking=min(p*0.27,max(p*0.07,(target-natural)/gaps))
    let horizontal=min(1.20,(target-gaps*tracking)/max(1,natural))
    return (attrs,sizes,horizontal,tracking,natural*horizontal+gaps*tracking)
}
struct FaceState {
    let day: Int, weekday: Int, hour: Double, minute: Double, second: Double
    init(_ date: Date, _ calendar: Calendar = .current) {
        let t = calendar.dateComponents([.day,.weekday,.hour,.minute,.second], from: date)
        day = t.day ?? 1
        weekday = t.weekday ?? 1
        second = Double(t.second ?? 0)
        minute = Double(t.minute ?? 0) + second / 60
        hour = Double((t.hour ?? 0) % 12) + minute / 60
    }
}

final class ClockView: NSView {
    var dial = savedDial()
    lazy var dialPhoto = faceURL(faces[dial]).flatMap(NSImage.init(contentsOf:))
    lazy var lensPhoto = refraction[faces[dial].file]?.image()
    var now = Date()
    var initialPoint: NSPoint?
    var initialOrigin = NSPoint.zero
    var startingInside = false
    var dragging = false
    var controls: (() -> NSMenu)?
    var resize: ((CGFloat) -> Void)?
    var resizing = false
    private var hoverZone:NSTrackingArea?
    private var light=CGPoint(x:-0.45,y:-0.55)
    private var wantedLight=CGPoint(x:-0.45,y:-0.55)
    private var lightStrength:CGFloat=0
    private var wantedStrength:CGFloat=0
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ p: NSPoint) -> NSView? {
        let local = convert(p, from: superview)
        return hypot(local.x-bounds.midX,local.y-bounds.midY) <= bounds.width/2 ? self : nil
    }
    func cycle() { select((dial+1)%names.count) }
    func select(_ index:Int) {
        guard names.indices.contains(index) else { return }; dial=index
        dialPhoto=faceURL(faces[dial]).flatMap(NSImage.init(contentsOf:))
        lensPhoto=refraction[faces[dial].file]?.image()
        defaults.set(dial,forKey:"dial")
        defaults.set(faces[dial].file,forKey:"dial-file")
        setAccessibilityLabel("\(names[dial]) floating clock")
        needsDisplay = true
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old=hoverZone {removeTrackingArea(old)}
        let area=NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseMoved,.mouseEnteredAndExited],owner:self,userInfo:nil)
        hoverZone=area;addTrackingArea(area)
    }
    private func updateLight(_ event:NSEvent) {
        let at=convert(event.locationInWindow,from:nil)
        let dx=(at.x-bounds.midX)/max(1,bounds.width/2)
        let dy=(at.y-bounds.midY)/max(1,bounds.height/2)
        guard hypot(dx,dy)<=1 else {wantedStrength=0;return}
        wantedLight=CGPoint(x:max(-0.9,min(0.9,dx)),y:max(-0.9,min(0.9,dy)))
        wantedStrength=1
    }
    override func mouseMoved(with event:NSEvent){updateLight(event)}
    override func mouseEntered(with event:NSEvent){updateLight(event)}
    override func mouseExited(with event:NSEvent){wantedStrength=0}
    func tickLight()->Bool {
        let dx=wantedLight.x-light.x,dy=wantedLight.y-light.y,ds=wantedStrength-lightStrength
        guard abs(ds)>0.003||(lightStrength>0.003&&hypot(dx,dy)>0.005) else{return false}
        light.x+=dx*0.19;light.y+=dy*0.19;lightStrength+=ds*0.18
        return true
    }
    private func paintGlassEdge(_ c:CGContext,_ lens:CGRect) {
        // A hairline specular shoulder, not a uniform ring. The lens core is
        // the selected face itself, refracted in build_refraction.py.
        let edge=lens.insetBy(dx:1.0,dy:1.0)
        let r=edge.height*0.29
        let line=CGPath(roundedRect:edge,cornerWidth:r,cornerHeight:r,transform:nil)
        c.saveGState();defer{c.restoreGState()}
        c.setLineWidth(0.63);c.addPath(line);c.replacePathWithStrokedPath();c.clip()
        let w=NSColor.white
        let colors=[w.withAlphaComponent(0.44).cgColor,w.withAlphaComponent(0.19).cgColor,
                    w.withAlphaComponent(0.045).cgColor,w.withAlphaComponent(0.25).cgColor]
        if let reflection=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
                colors:colors as CFArray,locations:[0,0.29,0.60,1]) {
            c.drawLinearGradient(reflection,start:CGPoint(x:edge.minX,y:edge.minY),
                end:CGPoint(x:edge.maxX,y:edge.maxY),options:[])
        }
    }
    private func paintGlassLight(_ c:CGContext,_ lens:CGRect,_ date:CGRect) {
        guard lightStrength>0.005 else{return}
        // A localized highlight in the clear glass only, never on the disk
        // or printed numeral. It follows pointer position within this view.
        let arc=CGMutablePath()
        arc.addRoundedRect(in:lens.insetBy(dx:2.0,dy:2.0),cornerWidth:8,cornerHeight:8)
        arc.addRoundedRect(in:date.insetBy(dx:-0.6,dy:-0.6),cornerWidth:1.8,cornerHeight:1.8)
        c.saveGState(); defer {c.restoreGState()}
        c.addPath(arc);c.clip(using:.evenOdd)
        let glow=CGPoint(x:lens.midX+light.x*lens.width*0.40,y:lens.midY+light.y*lens.height*0.38)
        let colors=[NSColor.white.withAlphaComponent(lightStrength*0.23).cgColor,
                    NSColor.white.withAlphaComponent(lightStrength*0.065).cgColor,
                    NSColor.white.withAlphaComponent(0).cgColor]
        guard let g=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:colors as CFArray,locations:[0,0.38,1]) else{return}
        c.drawRadialGradient(g,startCenter:glow,startRadius:0,endCenter:glow,endRadius:lens.width*0.48,options:[])
    }
    override func scrollWheel(with event:NSEvent) {
        guard resizing else { return }
        let velocity:CGFloat = event.hasPreciseScrollingDeltas ? 0.0035 : 0.07
        let delta = max(-0.20,min(0.20,event.scrollingDeltaY * velocity))
        if delta != 0 { resize?(bounds.width * (1 + delta)) }
    }
    override func rightMouseDown(with event:NSEvent) {
        if let menu = controls?() { NSMenu.popUpContextMenu(menu,with:event,for:self) }
    }
    override func mouseDown(with e:NSEvent) {
        guard !resizing, let window = window else { return }
        initialPoint = NSEvent.mouseLocation
        initialOrigin = window.frame.origin
        let p = convert(e.locationInWindow,from:nil)
        startingInside = hypot(p.x-bounds.midX,p.y-bounds.midY) <= bounds.width*0.275
        dragging = false
    }
    override func mouseDragged(with e:NSEvent) {
        updateLight(e)
        guard let start = initialPoint else { return }
        let p = NSEvent.mouseLocation
        let dx=p.x-start.x,dy=p.y-start.y
        if dragging || hypot(dx,dy) >= 5 {
            dragging = true
            window?.setFrameOrigin(.init(x:initialOrigin.x+dx,y:initialOrigin.y+dy))
        }
    }
    override func mouseUp(with e:NSEvent) {
        defer { initialPoint=nil }
        if resizing { resizing=false;return }
        if dragging, let window = window {
            let p = window.frame.origin
            defaults.set([Double(p.x),Double(p.y)],forKey:"position")
        } else if startingInside { cycle() }
    }

    override func draw(_ dirtyRect:NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext, let image=dialPhoto else { return }
        let selected=faces[dial]
        c.saveGState(); defer { c.restoreGState() }
        c.setBlendMode(.copy);c.setFillColor(NSColor.clear.cgColor);c.fill(bounds);c.setBlendMode(.normal)
        let scale = bounds.width/216
        c.scaleBy(x:scale,y:scale)
        let canvas = CGRect(x:0,y:0,width:216,height:216)
        // Exclude the nearly black source corners and retain the silver edge.
        c.addEllipse(in:canvas.insetBy(dx:0.9,dy:0.9));c.clip()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in:canvas,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        let t = FaceState(now)
        if let date=faceRect(selected.date){
            let opticalZoom:CGFloat=2.5
            let optics=refraction[selected.file]
            let width=optics?.width ?? max(39,min(43,date.width+17))
            let height=optics?.height ?? width*0.89
            let lensRect=CGRect(x:date.midX-width/2,y:date.midY-height/2,width:width,height:height)
            let paperW=optics?.paperWidth ?? width*0.645
            let paperH=optics?.paperHeight ?? height*0.46
            let window=CGRect(x:date.midX-paperW/2,y:date.midY-paperH/2,width:paperW,height:paperH)
            if let opticalScene=lensPhoto {
                opticalScene.draw(in:lensRect,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
                paintGlassEdge(c,lensRect)
            } else {
                cyclopsWheel?.draw(in:window,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
                cyclopsRim?.draw(in:lensRect,from:.zero,operation:.sourceOver,fraction:0.6,respectFlipped:true,hints:nil)
            }
            let numeral="\(t.day)" as NSString
            let nominalFont=min(8,width*0.195)
            let aspectX:CGFloat=1.13
            let aspectY:CGFloat=0.94
            let attrs:[NSAttributedString.Key:Any]=[
                .font:NSFont.monospacedDigitSystemFont(ofSize:nominalFont,weight:.medium),
                .foregroundColor:NSColor(calibratedWhite:0.05,alpha:1)]
            let sz=numeral.size(withAttributes:attrs)
            let margin=window.insetBy(dx:max(1.1,window.width*0.10),dy:max(0.6,window.height*0.06))
            let fit=dateFit(CGSize(width:sz.width*aspectX,height:sz.height*aspectY),in:margin,zoom:opticalZoom)
            c.saveGState()
            c.clip(to:margin)
            c.translateBy(x:date.midX,y:date.midY)
            c.scaleBy(x:opticalZoom*fit*aspectX,y:opticalZoom*fit*aspectY)
            numeral.draw(at:.init(x:-sz.width/2,y:-sz.height/2),withAttributes:attrs)
            c.restoreGState()
            paintGlassLight(c,lensRect,window)
        }
        if let day=faceRect(selected.day){
            // The weekday wheel is read through a wide curved cutout. Each
            // character follows the curve's baseline and tangent.
            let weekdays=["SUNDAY","MONDAY","TUESDAY","WEDNESDAY","THURSDAY","FRIDAY","SATURDAY"]
            let label=weekdays[max(0,min(6,t.weekday-1))]
            let letters=label.map{String($0) as NSString}
            let layout=weekdayLayout(letters, in:day)
            let half=day.width/2
            let sag=day.width*0.070
            var x = -layout.total/2
            c.saveGState()
            c.clip(to:day.insetBy(dx:1.5,dy:-1.60))
            for (letter,sz) in zip(letters,layout.sizes) {
                let advance=sz.width*layout.horizontal
                let mid=x+advance/2
                let y=sag*(mid/half)*(mid/half)
                let theta=atan(2*sag*mid/(half*half))
                c.saveGState()
                c.translateBy(x:day.midX+mid,y:day.midY+y-0.48)
                c.rotate(by:theta)
                c.scaleBy(x:layout.horizontal,y:1)
                letter.draw(at:.init(x:-sz.width/2,y:-sz.height/2),withAttributes:layout.attributes)
                c.restoreGState()
                x+=advance+layout.tracking
            }
            c.restoreGState()
        }
        let brightDial=selected.bright
        let greenRoman=selected.file=="dial-resized.png"
        let dayDate=selected.day != nil
        let metal:[CGFloat]
        switch selected.metal {
        case "yellow":metal=[0.86,0.70,0.40]
        case "rose":metal=[0.89,0.67,0.57]
        default:metal=[0.75,0.78,0.81]
        }
        func glint(_ mix:CGFloat)->CGColor {
            let rgb=metal.map{v in mix < 0 ? v*(1+mix) : v+(1-v)*mix}
            return NSColor(srgbRed:rgb[0],green:rgb[1],blue:rgb[2],alpha:1).cgColor
        }
        func hand(_ value:Double,_ units:Double,_ length:CGFloat,_ width:CGFloat) {
            let a=CGFloat(value/units*2*Double.pi)
            c.saveGState();defer {c.restoreGState()}
            c.translateBy(x:108,y:108);c.rotate(by:a)
            let outline=CGMutablePath()
            outline.move(to:.init(x:-width,y:5))
            outline.addLine(to:.init(x:-width*0.94,y:-length+1.25))
            outline.addLine(to:.init(x:-width*0.66,y:-length))
            outline.addLine(to:.init(x:width*0.66,y:-length))
            outline.addLine(to:.init(x:width*0.94,y:-length+1.25))
            outline.addLine(to:.init(x:width,y:5));outline.closeSubpath()
            let h=0.045*sin(a-0.7)
            let shades:[CGFloat]=greenRoman ? [-0.47,0.60,-0.72,-0.58,0.48,-0.48] : [-0.44,0.84,-0.29,-0.19,0.71,-0.42]
            let locations:[CGFloat]=[0,0.12+h,0.26+h,0.73,0.87,1]
            c.saveGState();c.addPath(outline);c.clip()
            if let spectrum=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
                colors:shades.map(glint) as CFArray,locations:locations) {
                c.drawLinearGradient(spectrum,start:.init(x:-width,y:0),end:.init(x:width,y:0),options:[])
            }
            // The green Roman design has short, flat-sided lume inserts,
            // not luminous swords. Day-Date jewelry dials keep polished batons.
            if greenRoman {
                let inset=CGRect(x:-width*0.30,y:-length+4.8,width:width*0.60,height:length*0.25)
                c.setFillColor(NSColor(srgbRed:0.92,green:0.93,blue:0.91,alpha:0.98).cgColor)
                c.addPath(CGPath(roundedRect:inset,cornerWidth:0.32,cornerHeight:0.32,transform:nil));c.fillPath()
            }
            c.restoreGState()
            c.addPath(outline);c.setStrokeColor(NSColor(calibratedWhite:brightDial ? 0.18:0.23,alpha:0.70).cgColor)
            c.setLineWidth(0.28);c.strokePath()
        }
        hand(t.hour,12,dayDate ? 48:46,dayDate ? 2.9:2.60)
        hand(t.minute,60,dayDate ? 72:76,dayDate ? 2.12:1.98)
        c.saveGState();c.translateBy(x:108,y:108);c.rotate(by:CGFloat(t.second/60*2*Double.pi))
        let reach:CGFloat=dayDate ? 87:92
        c.setFillColor(glint(brightDial ? -0.47:0.68))
        c.fill(.init(x:-0.47,y:-reach,width:0.94,height:reach+24))
        c.setFillColor(glint(brightDial ? -0.24:0.83))
        c.fill(.init(x:-0.38,y:-reach,width:0.25,height:reach+24))
        c.restoreGState()
        c.setFillColor(glint(0.49));c.fillEllipse(in:.init(x:104.6,y:104.6,width:6.8,height:6.8))
        c.setFillColor(glint(-0.63));c.fillEllipse(in:.init(x:105.6,y:105.6,width:4.8,height:4.8))
        c.setFillColor(glint(0.20));c.fillEllipse(in:.init(x:107.0,y:106.8,width:1.7,height:1.7))
    }
}

final class ClockPanel:NSPanel {
    override var canBecomeKey:Bool { false }
    override var canBecomeMain:Bool { false }
}

final class ClockApp:NSObject,NSApplicationDelegate,NSMenuDelegate {
    var panel: ClockPanel!
    var clock: ClockView!
    var status: NSStatusItem!
    var timer: Timer!
    func applicationDidFinishLaunching(_ notification:Notification) {
        let savedSize=defaults.double(forKey:"size")
        let side=clockSize(savedSize>0 ? savedSize : defaultSide)
        let size = NSRect(x:0,y:0,width:side,height:side)
        panel = ClockPanel(contentRect:size,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.hidesOnDeactivate=false;panel.acceptsMouseMovedEvents=true
        clock=ClockView(frame:size);clock.autoresizingMask=[.width,.height];panel.contentView=clock
        clock.controls={ [weak self] in self?.menu(context:true) ?? NSMenu() }
        clock.resize={ [weak self] n in self?.resizeClock(n) }
        clock.setAccessibilityLabel("\(names[clock.dial]) floating clock")
        if let p=defaults.array(forKey:"position") as? [Double],p.count==2,
           NSScreen.screens.contains(where: {$0.visibleFrame.intersection(.init(x:p[0],y:p[1],width:side,height:side)).width>=70 && $0.visibleFrame.intersection(.init(x:p[0],y:p[1],width:side,height:side)).height>=70}) {
            panel.setFrameOrigin(.init(x:p[0],y:p[1]))
        } else if let main=NSScreen.main {
            let f=main.visibleFrame;panel.setFrameOrigin(.init(x:f.maxX-side-24,y:f.maxY-side-24))
        }
        panel.orderFrontRegardless()
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image=NSImage(systemSymbolName:"clock",accessibilityDescription:"Floating Clock")
        status.menu=menu(context:false);status.menu?.delegate=self
        timer=Timer(timeInterval:1.0/30,repeats:true){[weak self] _ in
            guard let self = self else { return }
            let date=Date()
            let secondChanged=Int(date.timeIntervalSince1970) != Int(self.clock.now.timeIntervalSince1970)
            if secondChanged {self.clock.now=date}
            let reflectionChanged=self.clock.tickLight()
            if self.panel.isVisible&&(secondChanged||reflectionChanged) {self.clock.needsDisplay=true}
        }
        RunLoop.main.add(timer,forMode:.common)
    }
    func menuWillOpen(_ opened:NSMenu) {
        for item in opened.items {
            if item.action == #selector(toggleResize) {item.title=clock.resizing ? "Finish Resize" : "Resize"}
            if let sub=item.submenu {for dial in sub.items where dial.action==#selector(selectDial){dial.state=dial.tag==clock.dial ? .on:.off}}
        }
    }
    func menu(context:Bool)->NSMenu {
        let menu=NSMenu()
        let items:[(String,Selector)]=[
            (context ? "Close Clock" : "Show / Hide Clock",context ? #selector(hideClock) : #selector(toggle)),
            ("Next Dial",#selector(next)),(clock.resizing ? "Finish Resize" : "Resize",#selector(toggleResize)),
            ("Reset Size",#selector(resetSize)),("Quit Floating Clock",#selector(quit))]
        for (title,action) in items {
            let item=NSMenuItem(title:title,action:action,keyEquivalent:"")
            item.target=self;menu.addItem(item)
        }
        let choose=NSMenuItem(title:"Choose Dial",action:nil,keyEquivalent:"")
        let dialMenu=NSMenu()
        var section=""
        for (index,face) in faces.enumerated(){
            let group=face.group ?? "Classic Collection"
            if group != section {
                if !section.isEmpty {dialMenu.addItem(.separator())}
                let heading=NSMenuItem(title:group,action:nil,keyEquivalent:"")
                heading.isEnabled=false;dialMenu.addItem(heading);section=group
            }
            let m=NSMenuItem(title:face.name,action:#selector(selectDial),keyEquivalent:"")
            m.target=self; m.tag=index;m.state=context&&index==clock.dial ? .on:.off;m.toolTip=face.reference;dialMenu.addItem(m)
        }
        choose.submenu=dialMenu;menu.insertItem(choose,at:2)
        return menu
    }
    @objc func selectDial(_ item:NSMenuItem){clock.select(item.tag)}
    func resizeClock(_ requested:CGFloat) {
        let old=panel.frame
        var n=clockSize(requested)
        if let f=panel.screen?.visibleFrame { n=min(n,f.width,f.height) }
        var origin=NSPoint(x:old.midX-n/2,y:old.midY-n/2)
        if let f=panel.screen?.visibleFrame {
            origin.x=max(f.minX,min(f.maxX-n,origin.x))
            origin.y=max(f.minY,min(f.maxY-n,origin.y))
        }
        panel.setFrame(NSRect(origin:origin,size:NSSize(width:n,height:n)),display:true)
        defaults.set(Double(n),forKey:"size")
        defaults.set([Double(origin.x),Double(origin.y)],forKey:"position")
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        clock.needsDisplay=true;panel.orderFrontRegardless();return false
    }
    @objc func toggleResize(){clock.resizing.toggle()}
    @objc func resetSize(){resizeClock(defaultSide)}
    @objc func hideClock(){clock.resizing=false;panel.orderOut(nil)}
    @objc func toggle(){if panel.isVisible { hideClock() } else { clock.needsDisplay=true;panel.orderFrontRegardless() }}
    @objc func next(){clock.cycle()}
    @objc func quit(){NSApp.terminate(nil)}
}

if let i=CommandLine.arguments.firstIndex(of:"--export-previews"), CommandLine.arguments.count>i+1 {
    let folder=URL(fileURLWithPath:CommandLine.arguments[i+1],isDirectory:true)
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    _ = NSApplication.shared
    let side=432
    for (index,face) in faces.enumerated() {
        let clock=ClockView(frame:NSRect(x:0,y:0,width:side,height:side))
        clock.dial=index
        clock.now=Calendar.current.date(from:DateComponents(year:2026,month:2,day:21,hour:10,minute:9,second:38))!
        let bmp=clock.bitmapImageRepForCachingDisplay(in:clock.bounds)!
        clock.cacheDisplay(in:clock.bounds,to:bmp)
        try bmp.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(face.file))
    }
} else if CommandLine.arguments.contains("--self-test") {
    var c = Calendar(identifier:.gregorian)
    c.timeZone=TimeZone(secondsFromGMT:0)!
    let t = FaceState(Date(timeIntervalSince1970:86399),c)
    precondition(t.day==1 && t.second==59 && abs(t.minute-59.9833333)<0.00001 && t.hour>11.99)
    let next = FaceState(Date(timeIntervalSince1970:86400),c)
    precondition(next.day==2 && next.weekday==6 && next.hour==0 && next.minute==0 && next.second==0)
    precondition(cyclopsRim != nil && cyclopsWheel != nil)
    for d in 1...31 {
        let sample="\(d)" as NSString
        let size=sample.size(withAttributes:[.font:NSFont.monospacedDigitSystemFont(ofSize:8,weight:.medium)])
        let box=CGRect(x:0,y:0,width:17.6,height:13.0)
        let visual=CGSize(width:size.width*1.13,height:size.height*0.94)
        let k=2.5*dateFit(visual,in:box,zoom:2.5)
        precondition(visual.width*k<=box.width+0.001 && visual.height*k<=box.height+0.001)
    }
    precondition(faces.count>8 && Set(faces.map(\.file)).count==faces.count)
    precondition(clockSize(120)==132 && clockSize(800)==540 && clockSize(200)==200)
    for face in faces {
        let url=faceURL(face)!
        if face.date != nil {
            precondition(faceRect(face.date) != nil)
            precondition(refraction[face.file]?.image() != nil)
        }
        if let opening=faceRect(face.day) {
            for name in ["SUNDAY","MONDAY","TUESDAY","WEDNESDAY","THURSDAY","FRIDAY","SATURDAY"] {
                let layout=weekdayLayout(name.map{String($0) as NSString},in:opening)
                precondition(layout.total <= opening.width*0.781 && layout.total >= opening.width*0.56, "\(name): width \(layout.total/opening.width)")
                precondition(layout.horizontal > 0.55 && layout.horizontal <= 1.20, "\(name): scale \(layout.horizontal)")
            }
        }
        let image=NSBitmapImageRep(data:try! Data(contentsOf:url))!
        precondition(image.pixelsWide==864 && image.pixelsHigh==864)
    }
    print("PASS: midnight/date rollover, hand angles, \(faces.count) bundled dial images")
} else {
    let app=NSApplication.shared
    app.setActivationPolicy(.accessory)
    let delegate=ClockApp()
    app.delegate=delegate
    withExtendedLifetime(delegate){app.run()}
}
