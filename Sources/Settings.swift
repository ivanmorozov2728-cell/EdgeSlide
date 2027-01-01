import SwiftUI

private enum Pane: String, CaseIterable {
    case pad = "Края", feedback = "Отклик", audio = "Звук", protection = "Защита", style = "Оформление", system = "Основные"
    var icon: String {
        switch self {
        case .pad: return "rectangle.inset.filled"
        case .feedback: return "waveform"
        case .audio: return "speaker.wave.2"
        case .protection: return "hand.raised"
        case .style: return "paintpalette"
        case .system: return "gearshape"
        }
    }
}

private struct FingerOverlay: View {
    @ObservedObject var preview: TouchPreview
    var body: some View {
        GeometryReader { geo in
            if let p = preview.point {
                Circle().fill(.white).frame(width:15,height:15)
                    .overlay(Circle().stroke(.black.opacity(0.18)))
                    .shadow(color:.black.opacity(0.28),radius:4,y:2)
                    .position(x:p.x*geo.size.width,y:p.y*geo.size.height)
            }
        }.allowsHitTesting(false)
    }
}

private extension Shortcut {
    var symbol: String {
        switch self {
        case .off: return "minus"
        case .screenshot: return "camera"
        case .pause: return "pause.fill"
        case .mute: return "speaker.slash.fill"
        case .dim: return "sun.min.fill"
        case .play: return "playpause.fill"
        case .keys: return "keyboard"
        }
    }
}

private struct PadView: View {
    let taps: Bool
    @ObservedObject var model: Model
    @Binding var selected: Side
    @Environment(\.colorScheme) var scheme
    var body: some View {
        GeometryReader { geo in
            let shape = RoundedRectangle(cornerRadius:22,style:.continuous)
            ZStack {
                shape.fill(LinearGradient(colors:scheme == .dark ? [Color(white:0.25),Color(white:0.15)] : [Color(white:0.99),Color(white:0.88)],startPoint:.topLeading,endPoint:.bottomTrailing))
                VStack(spacing:6) {
                    Image(systemName:model.calibration == nil ? "hand.draw" : "scope").font(.system(size:25,weight:.light))
                    if let side = model.calibration {
                        Text("\(side.name) · \(model.samples.count)/3").bold()
                        Text(side.horizontal ? "Ведите вдоль края ↔" : "Ведите вдоль края ↕")
                    } else {
                        Text(selected.name).font(.headline)
                        Text(taps ? "Двойное касание" : model.options.edit ? "Тяните за границу" : "Проведите по краю").font(.caption).foregroundStyle(.secondary)
                    }
                }
                ForEach([Side.top,.bottom,.left,.right],id:\.self) { side in
                    band(side,geo.size)
                }
                if model.options.showTouch { FingerOverlay(preview:model.preview) }
            }.clipShape(shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.14)))
                .coordinateSpace(name:"surface")
                .shadow(color:.black.opacity(0.09),radius:6,y:3)
        }
    }

    private func forZone(_ action: Shortcut, at point: CGFloat, horizontal: Bool, width: CGFloat, tint: Color) -> some View {
        let size = min(16,width*0.66)
        return Image(systemName:action.symbol).resizable().scaledToFit()
            .frame(width:size,height:size).foregroundStyle(tint)
            .opacity(action == .off ? 0.5 : 1)
            .position(x:horizontal ? point : width/2,y:horizontal ? width/2 : point)
    }

    private func band(_ side: Side,_ size: CGSize) -> some View {
        let o = model.options
        let strip = o.strips[side.rawValue]
        let tint = o.color(strip.action)
        let horizontal = side.horizontal
        let extent = horizontal ? size.height : size.width
        let width = strip.width * extent / 100
        let far = side == .right || side == .bottom
        let center = far ? extent-width/2 : width/2
        let track = SlideScale(side:side,strips:o.strips)
        let start = track.lower * size.width
        let end = (1-track.upper) * size.width
        let length = horizontal ? size.width-start-end : size.height
        let split = strip.zones
        let cut = length * split.boundary / 100
        let on = strip.enabled
        let highlight = model.active == side
        return ZStack {
            if on || side == selected {
                let mid = horizontal ? (size.width+start-end)/2 : size.height/2
                ZStack {
                    Rectangle().fill(tint.opacity(!on ? 0.06 : highlight ? 0.55 : selected == side ? 0.32 : 0.17))
                    if taps && split.enabled {
                        Rectangle().fill(tint.opacity(0.13))
                            .frame(width:horizontal ? cut : width,height:horizontal ? width : cut)
                            .position(x:horizontal ? cut/2 : width/2,y:horizontal ? width/2 : cut/2)
                        forZone(split.first,at:cut/2,horizontal:horizontal,width:width,tint:tint)
                        forZone(split.second,at:(length+cut)/2,horizontal:horizontal,width:width,tint:tint)
                        Capsule().fill(tint)
                            .frame(width:horizontal ? 3 : width,height:horizontal ? width : 3)
                            .padding(6).contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance:1,coordinateSpace:.named("surface")).onChanged { value in
                                guard o.edit else { return }
                                selected = side
                                let distance = horizontal ? value.location.x-start : value.location.y
                                model.options.strips[side.rawValue].zones.boundary = min(80,max(20,(distance/length*20).rounded()*5))
                            })
                            .position(x:horizontal ? cut : width/2,y:horizontal ? width/2 : cut)
                    } else {
                        Image(systemName:taps ? strip.tap.symbol : on ? strip.action.icon : "plus")
                            .resizable().scaledToFit().frame(width:min(18,width*0.65),height:min(18,width*0.65))
                            .foregroundStyle(tint)
                    }
                }.frame(width:horizontal ? size.width-start-end : width,height:horizontal ? width : size.height)
                .position(x:horizontal ? mid : center,y:horizontal ? center : mid)
                .onTapGesture { if model.calibration == nil { selected = side } }
                if !taps && o.edit && model.calibration == nil {
                    let edge = far ? extent-width : width
                    Capsule().fill(tint).frame(width:horizontal ? 44 : 4,height:horizontal ? 4 : 44)
                        .padding(7).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance:1,coordinateSpace:.named("surface")).onChanged { value in
                            let p = horizontal ? value.location.y : value.location.x
                            selected = side
                            model.options.strips[side.rawValue].width = min(25,max(5,((far ? extent-p : p)/extent*100).rounded()))
                        })
                        .position(x:horizontal ? mid : edge,y:horizontal ? edge : mid)
                }
            }
        }.frame(width:size.width,height:size.height)
    }
}

private extension View {
    func card() -> some View {
        self.padding(15).background(.background.opacity(0.76),in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).stroke(.primary.opacity(0.07)))
    }
    @ViewBuilder func glassPanel(_ on: Bool) -> some View {
        if #available(macOS 26.0,*),on {
            self.glassEffect(.regular,in:RoundedRectangle(cornerRadius:24))
        } else { self.background(on ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(Color(nsColor:.controlBackgroundColor)),in:RoundedRectangle(cornerRadius:24)) }
    }
}

struct SettingsView: View {
    @ObservedObject var model: Model
    @AppStorage("selectedPane") private var section = Pane.pad
    @AppStorage("selectedSide") private var side = Side.left
    @AppStorage("editingTaps") private var editingTaps = false
    private var strip: Binding<Strip> { $model.options.strips[side.rawValue] }
    private var o: Options { model.options }
    var body: some View {
        HStack(spacing:14) {
            VStack(alignment:.leading,spacing:9) {
                HStack(spacing:7) {
                    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:38,height:38)
                    Text("EdgeSlide").font(.system(size:21,weight:.bold,design:.rounded))
                }.padding(.bottom,9)
                ForEach(Pane.allCases,id:\.self) { pane in
                    Button {
                        if section != pane { model.calibrate(nil) }
                        section = pane
                    } label: {
                        HStack(spacing:10) {
                            Image(systemName:pane.icon).frame(width:20).foregroundStyle(section == pane ? Color.white : .accentColor)
                            Text(pane.rawValue).fontWeight(.medium)
                            Spacer()
                        }.padding(.horizontal,10).frame(height:35)
                            .background(section == pane ? Color.accentColor : .clear,in:RoundedRectangle(cornerRadius:11))
                            .foregroundStyle(section == pane ? Color.white : .primary)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Spacer()
                if (o.lock || model.blockTapClicks) && !model.cursorReady {
                    Button("Разрешить доступ") { CursorLock.shared.requestAccess() }.controlSize(.small)
                }
                if !model.connected { Button("Переподключить") { model.connect() } }
                Divider()
                toggleRow("Жесты",isOn:Binding(get:{model.enabled},set:model.setEnabled)).toggleStyle(.switch)
                HStack(spacing:5) {
                    Circle().fill(model.running ? Color.green : .orange).frame(width:7,height:7)
                    Text(model.status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }.padding(14).frame(width:194).glassPanel(o.glass)
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Text(section.rawValue).font(.system(size:23,weight:.bold,design:.rounded))
                    Spacer()
                    ForEach([Control.brightness,.volume],id:\.self) { action in
                        Label(model.label(action),systemImage:action.icon).foregroundStyle(o.color(action)).monospacedDigit()
                    }
                }.padding(.horizontal,5)
                if let error = model.error {
                    HStack { Text(error).font(.callout); Spacer(); Button("OK") { model.error = nil } }.foregroundStyle(.orange)
                }
                ScrollView {
                    VStack(spacing:12) {
                        switch section {
                        case .pad: edges
                        case .feedback: feedback
                        case .audio: audio
                        case .protection: protection
                        case .style: style
                        case .system: general
                        }
                    }.frame(maxWidth:.infinity).padding(.horizontal,5).padding(.vertical,4)
                }.id(section)
            }.frame(width:530)
        }.padding(.horizontal,18).padding(.bottom,16).padding(.top,5).frame(width:774,height:600)
        .toggleStyle(.switch).controlSize(.small)
        .background {
            if o.glass {
                LinearGradient(colors:[o.color(.volume).opacity(0.15),Color.clear,o.color(.seek).opacity(0.08)],startPoint:.topLeading,endPoint:.bottomTrailing)
            }
        }
    }

    func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title,isOn:isOn).labelsHidden().accessibilityLabel(title)
        }.contentShape(Rectangle())
    }

    func range(_ title: String,_ value: Binding<Double>,_ bounds: ClosedRange<Double>,_ step: Double,_ format: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Slider(value:value,in:bounds,step:step).frame(width:185).accessibilityLabel(title)
            Text(String(format:format,value.wrappedValue)).monospacedDigit().frame(width:65,alignment:.trailing)
        }
    }

    @ViewBuilder private var edges: some View {
        Picker("Край",selection:$side) {
            ForEach(Side.allCases,id:\.self) { s in Text(s.name).tag(s) }
        }.pickerStyle(.segmented).labelsHidden().disabled(model.calibration != nil)
        Picker("Жест",selection:$editingTaps) {
            Text("Свайп").tag(false)
            Text("Двойное касание").tag(true)
        }.pickerStyle(.segmented).labelsHidden().disabled(model.calibration != nil)
        PadView(taps:editingTaps,model:model,selected:$side).frame(width:350,height:212).padding(.vertical,3)
            .onAppear { model.padVisible = true }
            .onDisappear { model.padVisible = false }
        if editingTaps { tapSettings } else { swipeSettings }
        if let tip = model.notice { Text(tip).foregroundStyle(.secondary) }
    }

    private func shortcutPicker(_ title: String, _ value: Binding<Shortcut>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title,selection:value) {
                ForEach(Shortcut.allCases,id:\.self) { t in Label(t.rawValue,systemImage:t.symbol).tag(t) }
            }.labelsHidden().frame(width:222).accessibilityLabel(title)
        }
    }

    @ViewBuilder private var tapSettings: some View {
        VStack(spacing:11) {
            toggleRow("Край включён",isOn:strip.enabled)
            toggleRow("Разделить край на две зоны",isOn:strip.zones.enabled)
            Divider()
            if strip.wrappedValue.zones.enabled {
                shortcutPicker(side.horizontal ? "Левая часть" : "Верхняя часть",strip.zones.first)
                shortcutPicker(side.horizontal ? "Правая часть" : "Нижняя часть",strip.zones.second)
                range(side.horizontal ? "Граница слева" : "Граница сверху",strip.zones.boundary,20...80,5,"%.0f%%")
            } else {
                shortcutPicker("Весь край",strip.tap)
            }
        }.card()
        VStack(alignment:.leading,spacing:5) {
            toggleRow("Блокировать клики при касании",isOn:$model.blockTapClicks)
            if model.blockTapClicks {
                Text(model.cursorReady ? "Во всех зонах с назначенной командой блокируется и первый одиночный клик." : "Для блокировки кликов разрешите EdgeSlide универсальный доступ.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.card()
    }

    @ViewBuilder private var swipeSettings: some View {
        VStack(spacing:11) {
            HStack {
                Toggle("Край включён",isOn:strip.enabled)
                Spacer()
                Picker("Действие",selection:strip.action) {
                    ForEach(Control.allCases,id:\.self) { a in Text(a.rawValue).tag(a) }
                }.labelsHidden().frame(width:222).accessibilityLabel("Действие")
            }
            Divider()
            range(side.horizontal ? "Высота зоны" : "Ширина зоны",strip.width,5...25,1,"%.0f%%").tint(o.color(strip.wrappedValue.action))
            range(o.independent ? "Чувствительность" : "Общая чувствительность",o.independent ? strip.speed : $model.speed,0.5...2.5,0.05,"%.2f×")
            HStack {
                Text(strip.wrappedValue.action == .seek ? "1× — полный ход на выбранное время" : "1× — полный ход на 100%")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Вернуть 1×") {
                    if o.independent { strip.speed.wrappedValue = 1 } else { model.speed = 1 }
                }.disabled(abs((o.independent ? strip.wrappedValue.speed : model.speed) - 1) < 0.0001)
            }
            toggleRow("Обратное направление",isOn:strip.reversed)
        }.card().disabled(model.calibration != nil)
        HStack {
            if model.calibration == nil {
                if strip.wrappedValue.calibration != nil {
                    Toggle("Применять калибровку",isOn:strip.useCalibration)
                    Button("Сбросить") { strip.wrappedValue.calibration = nil }
                }
                Spacer()
                Button("Калибровать…") { model.calibrate(side) }
                    .disabled(!model.running || !strip.wrappedValue.enabled || strip.wrappedValue.action == .off)
            } else {
                Text("Трижды проведите по краю на ⅓ длины, отрывая палец.")
                Spacer()
                Button("Отмена") { model.calibrate(nil) }
            }
        }

    }

    @ViewBuilder private var feedback: some View {
        VStack(spacing:13) {
            toggleRow("Виброотклик",isOn:$model.haptics)
            Divider()
            toggleRow("Усилить щелчок на 0, 25, 50, 75 и 100%",isOn:$model.options.smart).disabled(!model.haptics)
            Picker("Шаг вибрации",selection:$model.options.tickStep) {
                ForEach([1,2,5,10],id:\.self) { Text("\($0)%").tag($0) }
            }.pickerStyle(.segmented).disabled(!model.haptics)
            HStack {
                Button("Обычный щелчок") { model.previewTick() }
                Button("Усиленный щелчок") { model.previewTick(true) }
            }
        }.card()
        VStack(spacing:13) {
            Text("Двойные касания").font(.headline).frame(maxWidth:.infinity,alignment:.leading)
            HStack {
                Picker("Отклик",selection:$model.tapHaptic) {
                    ForEach(TapHaptic.allCases,id:\.self) { mode in Text(mode.title).tag(mode) }
                }.pickerStyle(.segmented)
                Button("Проверить") { model.playTapHaptic() }
                    .disabled(model.tapHaptic == .off)
            }.disabled(!model.haptics)
            Text(model.haptics ? "Один щелчок при распознавании жеста. Сила одинакова для всех зон и команд." : "Для выбора силы щелчка включите виброотклик выше.")
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading)
            range("Интервал",$model.options.interval,0.22...0.6,0.02,"%.2f с")
            range("Приглушить экран до",Binding(get:{o.dimLevel*100},set:{model.options.dimLevel = $0/100}),2...40,1,"%.0f%%")
            Text("Назначьте действие в разделе «Края». «Только пауза» не запускает воспроизведение повторно. В автоматическом режиме команды паузы направляются системному проигрывателю.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.card()
        VStack(alignment:.leading,spacing:12) {
            Label("Снимок экрана",systemImage:"camera").font(.headline)
            Picker("Режим",selection:$model.shotMode) {
                ForEach(ShotMode.allCases,id:\.self) { mode in Text(mode.rawValue).tag(mode) }
            }.pickerStyle(.segmented)
            Picker("Куда сохранить",selection:$model.shotClipboard) {
                Text("Рабочий стол · PNG").tag(false)
                Text("Буфер обмена").tag(true)
            }.pickerStyle(.segmented)
            toggleRow("Без звука",isOn:$model.silentShot)
            Button("Настройки записи экрана…") {
                if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            }
            Text("Вызовите снимок из строки меню или двойным касанием. В режиме «Буфер обмена» вставьте изображение через ⌘V. Файл в этом режиме не создаётся. Для отмены выбора нажмите Esc.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.card()
    }

    @ViewBuilder private var audio: some View {
        MixerView(mixer:model.mixer)
        VStack(spacing:12) {
            Text("Музыка и видео").font(.headline).frame(maxWidth:.infinity,alignment:.leading)
            Picker("Приложение",selection:$model.options.player) {
                ForEach(Player.allCases,id:\.self) { p in Text(p.rawValue).tag(p) }
            }
            range("Перемотка за проход",$model.options.seekSeconds,10...180,5,"%.0f с")
            Text("Для перемотки и громкости выберите действие в «Краях». Команда отправляется после отрыва пальца. Автовыбор предпочитает активный проигрыватель, затем Spotify, Музыку и QuickTime. macOS может запросить разрешение на автоматизацию.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.card()
    }

    @ViewBuilder private var protection: some View {
        VStack(spacing:14) {
            toggleRow("Защита при печати и от ладони",isOn:$model.protection)
            range("Пауза после печати",$model.options.cooldown,0.2...1.5,0.05,"%.2f с").disabled(!model.protection)
            Text("Касания, начатые во время паузы, игнорируются до отрыва пальца. EdgeSlide получает только время с момента нажатия и отпускания клавиши.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            toggleRow("Адаптировать допуск к моим жестам",isOn:$model.options.adapt)
            HStack {
                Text("Учитываются длинные успешные жесты. Координаты не сохраняются.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Spacer()
                Button("Сбросить") { for i in o.strips.indices { model.options.strips[i].learned = 0.18 } }
            }
            Divider()
            toggleRow("Приостанавливать при подключении мыши",isOn:$model.options.pauseMouse)
        }.card()
        VStack(spacing:12) {
            toggleRow("Исключения приложений",isOn:$model.options.useExceptions)
            Text("Жесты приостанавливаются, пока выбранное приложение активно.").frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.secondary)
            ForEach(o.exceptions.keys.sorted(),id:\.self) { id in
                HStack {
                    Text(o.exceptions[id] ?? id)
                    Spacer()
                    Button("Удалить") { model.options.exceptions.removeValue(forKey:id) }
                }
            }
            Button("Добавить приложение…") { model.addException() }
        }.card()
    }

    @ViewBuilder private var style: some View {
        VStack(spacing:13) {
            toggleRow("Liquid Glass",isOn:$model.options.glass)
            toggleRow("Один значок в строке меню",isOn:$model.options.compact)
            toggleRow("Редактировать зоны перетаскиванием",isOn:$model.options.edit)
            toggleRow("Показывать положение пальца",isOn:$model.options.showTouch)
        }.card()
        VStack(spacing:12) {
            HStack {
                Toggle("Подсветка края экрана",isOn:$model.options.glow)
                Spacer()
                Button("Показать") { model.glow.show(side,value:0.66,color:o.color(strip.wrappedValue.action),options:o) }.disabled(!o.glow)
            }
            range("Толщина",$model.options.thickness,2...12,1,"%.0f пт").disabled(!o.glow)
            range("Время показа",$model.options.glowTime,0.3...2,0.1,"%.1f с").disabled(!o.glow)
        }.card()
        VStack(spacing:11) {
            toggleRow("Свои цвета",isOn:$model.options.useColors)
            Divider()
            ForEach(Control.allCases.filter { $0 != .off },id:\.self) { a in
                HStack {
                    Label(a.rawValue,systemImage:a.icon).foregroundStyle(o.color(a))
                    Spacer()
                    ColorPicker(a.rawValue,selection:Binding(get:{o.color(a)},set:{model.options.setColor($0,for:a)}),supportsOpacity:false).labelsHidden()
                }.disabled(!o.useColors)
            }
            Button("Вернуть стандартные цвета") { model.options.colors = [:] }
        }.card()
    }

    @ViewBuilder private var general: some View {
        VStack(spacing:14) {
            toggleRow("Открывать при входе в систему",isOn:Binding(get:{model.login},set:model.setLogin))
            toggleRow("Отдельная чувствительность каждого края",isOn:$model.options.independent)
            toggleRow("Фиксировать курсор во время жеста",isOn:$model.options.lock)
            if (o.lock || model.blockTapClicks) && !model.cursorReady {
                Text("Разрешите EdgeSlide универсальный доступ для фиксации курсора и блокировки кликов.").foregroundStyle(.secondary)
                Button("Разрешить…") { CursorLock.shared.requestAccess() }
            }
            Button("Переподключить трекпад") { model.connect() }
        }.card()
        VStack(spacing:12) {
            Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:76,height:76)
            Text("EdgeSlide " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")).font(.headline)
            Text("Настройки сохраняются на этом Mac.").foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity).card()
    }
}

private struct MixerView: View {
    @ObservedObject var mixer: AppMixer
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Label("Громкость приложения",systemImage:"slider.horizontal.3").font(.headline)
                Spacer()
                if mixer.active { Text("Подключено").foregroundStyle(.green) }
            }
            if #available(macOS 14.2,*) {
                Text("Выберите один процесс, который сейчас воспроизводит звук. Действие «Громкость приложения» будет управлять им вместо проигрывателя.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                HStack {
                    Picker("Процесс",selection:$mixer.pid) {
                        Text(mixer.choices.isEmpty ? "Нет активных процессов" : "Выбрать приложение").tag(Int32(0))
                        ForEach(mixer.choices.keys.sorted(),id:\.self) { id in
                            Text("\(mixer.choices[id] ?? "") · \(String(id))").tag(id)
                        }
                    }.disabled(mixer.active)
                    Button("Обновить") { mixer.scan() }.disabled(mixer.active)
                }
                HStack {
                    Text("Громкость")
                    Slider(value:$mixer.level,in:0...1).accessibilityLabel("Громкость процесса")
                    Text("\(Int((mixer.level*100).rounded()))%").monospacedDigit().frame(width:44)
                }.disabled(mixer.pid == 0)
                Text("При подключении macOS запросит доступ к системному аудио. Звук обрабатывается локально без сохранения. Отключение вернёт исходную громкость.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Button(mixer.active ? "Отключить" : "Подключить") {
                    if mixer.active { mixer.stop() } else { mixer.start() }
                }.disabled(mixer.pid == 0)
                if let info = mixer.message { Text(info).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true) }
            } else { Text("Управление аудиопроцессами доступно с macOS 14.2.") }
        }.card().onAppear { mixer.scan() }
    }
}
