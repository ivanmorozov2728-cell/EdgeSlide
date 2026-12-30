import SwiftUI

private let amber = Color(red:1,green:0.63,blue:0.12)
private let blue = Color(red:0.18,green:0.56,blue:1)
private extension Control {
    var tint: Color { self == .brightness ? amber : self == .volume ? blue : .secondary }
}

private struct FingerOverlay: View {
    @ObservedObject var preview: TouchPreview
    var body: some View {
        GeometryReader { geo in
            ZStack {
                VStack(spacing:10) {
                    Image(systemName:"hand.draw").font(.system(size:32,weight:.light))
                    Text("Ведите строго вверх или вниз").font(.headline)
                    Text("Начните у края трекпада").font(.callout).foregroundStyle(.secondary)
                }.opacity(preview.point == nil ? 0.85 : 0.18)
                if let p = preview.point {
                    Circle().fill(.white).frame(width:17,height:17)
                        .overlay(Circle().stroke(.black.opacity(0.18)))
                        .shadow(color:.black.opacity(0.28),radius:4,y:2)
                        .position(x:p.x*geo.size.width,y:p.y*geo.size.height)
                }
            }.frame(width:geo.size.width,height:geo.size.height)
        }
    }
}

struct PadView: View {
    @ObservedObject var model: Model
    @Environment(\.colorScheme) var scheme
    var body: some View {
        GeometryReader { geo in
            let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)
            ZStack {
                shape.fill(LinearGradient(colors: scheme == .dark ? [Color(white:0.25),Color(white:0.17)] : [Color(white:0.975),Color(white:0.89)],startPoint:.top,endPoint:.bottom))
                HStack(spacing:0) {
                    band(model.left, left:true).frame(width:geo.size.width*model.leftWidth/100)
                    Spacer()
                    band(model.right, left:false).frame(width:geo.size.width*model.rightWidth/100)
                }.opacity(model.enabled ? 1 : 0.35)
                FingerOverlay(preview:model.preview)
            }.clipShape(shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.19),lineWidth:1))
            .shadow(color:.black.opacity(0.09),radius:6,y:3)
        }.aspectRatio(1.65,contentMode:.fit)
    }

    func band(_ action: Control,left: Bool) -> some View {
        let active = model.activeLeft == left
        return ZStack {
            action.tint.opacity(active ? 0.5 : 0.18)
            VStack(spacing:16) {
                Image(systemName:"chevron.up")
                Image(systemName:action.icon).font(.system(size:19))
                Image(systemName:"chevron.down")
            }.font(.system(size:12,weight:.semibold)).foregroundStyle(action.tint)
        }.overlay(alignment:left ? .trailing : .leading) {
            Rectangle().fill(action.tint.opacity(0.55)).frame(width:1)
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: Model
    var body: some View {
        VStack(spacing:18) {
            HStack {
                VStack(alignment:.leading,spacing:4) {
                    Text("EdgeSlide").font(.system(size:26,weight:.bold,design:.rounded))
                    HStack(spacing:6) {
                        Circle().fill(!model.connected ? Color.orange : model.enabled ? .green : .gray).frame(width:7,height:7)
                        Text(!model.connected ? "Трекпад не найден" : model.enabled ? "Жесты включены" : "На паузе").foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if !model.connected { Button("Повторить") { model.connect() } }
                Toggle("Включить жесты",isOn:Binding(get:{model.enabled},set:{model.enabled = $0; model.updateBar()} )).labelsHidden().toggleStyle(.switch).accessibilityLabel("Включить жесты")
            }
            PadView(model:model).frame(width:396,height:240)
            HStack(spacing:14) {
                editor("Левый край",action:$model.left,width:$model.leftWidth)
                editor("Правый край",action:$model.right,width:$model.rightWidth)
            }
            VStack(spacing:12) {
                HStack {
                    Label("Чувствительность",systemImage:"slider.horizontal.3")
                    Spacer()
                    Slider(value:$model.speed,in:0.5...2.5,step:0.05).frame(width:185).accessibilityLabel("Чувствительность")
                    Text(String(format:"%.2f×",model.speed)).monospacedDigit().frame(width:53,alignment:.trailing)
                }
                Divider()
                HStack {
                    Label("Защита при печати и от ладони",systemImage:"hand.raised")
                    Spacer()
                    Toggle("Защита при печати и от ладони",isOn:$model.protection)
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }.help("Игнорировать касания ладонью и жесты в течение 0,45 с после печати")
                Divider()
                HStack {
                    Label("Виброотклик при изменении уровня",systemImage:"waveform")
                    Spacer()
                    Button("Проверить") { model.previewTick() }.controlSize(.small)
                    Toggle("Виброотклик", isOn:$model.haptics)
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
                Divider()
                Toggle(isOn:Binding(get:{model.login},set:model.setLogin)) {
                    Label("Открывать при входе в систему",systemImage:"power")
                }.toggleStyle(.switch).controlSize(.small)
            }.padding(15).background(.background,in:RoundedRectangle(cornerRadius:15))
            if !model.cursorReady {
                HStack {
                    Text("Чтобы курсор оставался на месте, разрешите EdgeSlide универсальный доступ.")
                        .font(.callout).fixedSize(horizontal:false, vertical:true)
                    Spacer()
                    Button("Разрешить…") { CursorLock.shared.requestAccess() }
                }
            }
            if let error = model.error {
                Text(error).font(.callout).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(.horizontal,26).padding(.bottom,24).padding(.top,8).frame(width:570)
        .background(Color(nsColor:.windowBackgroundColor))
    }

    func editor(_ title: String, action: Binding<Control>, width: Binding<Double>) -> some View {
        let item = action.wrappedValue
        return VStack(spacing:12) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if item != .off {
                    Image(systemName:item.icon).foregroundStyle(item.tint)
                    Text(model.label(item)).monospacedDigit()
                }
            }
            Picker(title,selection:action) {
                ForEach(Control.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }.labelsHidden().frame(maxWidth:.infinity)
            HStack {
                Text("Ширина").foregroundStyle(.secondary)
                Slider(value:width,in:5...25,step:1).tint(item.tint).accessibilityLabel("Ширина — \(title)")
                Text("\(Int(width.wrappedValue))%").monospacedDigit().frame(width:35,alignment:.trailing)
            }.disabled(item == .off)
        }.padding(15).background(.background,in:RoundedRectangle(cornerRadius:15))
    }
}
