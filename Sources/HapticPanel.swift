import SwiftUI

struct HapticPanel: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(spacing:16) {
            row("При прокрутке", "Когда меняете уровень свайпом по краю.",
                "arrow.up.arrow.down", .blue, $model.haptics.swipe)
            Divider()
            row("При двойном касании", "Один щелчок при втором касании края.",
                "hand.tap.fill", .indigo, $model.haptics.doubleTap)
        }.card()
    }

    private func row(_ title: String, _ detail: String, _ icon: String,
                     _ color: Color, _ enabled: Binding<Bool>) -> some View {
        HStack(spacing:12) {
            Image(systemName:icon).font(.system(size:16,weight:.medium))
                .foregroundStyle(color).frame(width:36,height:36)
                .background(color.opacity(0.13),in:RoundedRectangle(cornerRadius:10))
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle(title,isOn:enabled).labelsHidden()
        }
    }
}
