import SwiftUI

extension View {
    func setupSaveAlert(isPresented: Binding<Bool>) -> some View {
        alert("Couldn't Save Setup", isPresented: isPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your choices are still here. Try again in a moment.")
        }
    }
}
