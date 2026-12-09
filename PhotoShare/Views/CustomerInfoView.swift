import SwiftUI

struct CustomerInfoView: View {
    @Environment(PhotoSession.self) private var session
    let onStart: () -> Void

    private enum Field { case name, phone }
    @FocusState private var focused: Field?

    private var trimmedName: String {
        session.customerName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValid: Bool {
        !trimmedName.isEmpty && session.normalizedPhone != nil
    }

    var body: some View {
        @Bindable var session = session

        Form {
            Section {
                TextField("Name", text: $session.customerName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .focused($focused, equals: .name)
                    .submitLabel(.next)
                    .onSubmit { focused = .phone }

                TextField("Mobile number", text: $session.phoneNumber)
                    .keyboardType(.phonePad)
                    .focused($focused, equals: .phone)
            } header: {
                Text("Customer")
            } footer: {
                if !session.phoneNumber.isEmpty && session.normalizedPhone == nil {
                    Text("Enter a valid mobile number. Use a leading + for international numbers.")
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    focused = nil
                    onStart()
                } label: {
                    Label("Open Camera", systemImage: "camera.fill")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!isValid)
            }
        }
        .navigationTitle("New Customer")
        .onAppear {
            if session.customerName.isEmpty { focused = .name }
        }
    }
}
