import SwiftUI

struct CustomerInfoView: View {
    @Environment(PhotoSession.self) private var session
    let onStart: () -> Void

    private enum Field { case name, phone, email }
    @FocusState private var focused: Field?

    private var trimmedName: String {
        session.customerName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var phoneIsInvalid: Bool {
        !session.phoneNumber.trimmingCharacters(in: .whitespaces).isEmpty && session.normalizedPhone == nil
    }

    private var emailIsInvalid: Bool {
        !session.email.trimmingCharacters(in: .whitespaces).isEmpty && session.normalizedEmail == nil
    }

    /// Name is required. Phone and email are optional (needed only to send by SMS / email),
    /// but if entered they must be valid.
    private var isValid: Bool {
        !trimmedName.isEmpty && !phoneIsInvalid && !emailIsInvalid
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

                TextField("Mobile number (optional)", text: $session.phoneNumber)
                    .keyboardType(.phonePad)
                    .focused($focused, equals: .phone)

                TextField("Email (optional)", text: $session.email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focused, equals: .email)
                    .submitLabel(.done)
            } header: {
                Text("Customer")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if phoneIsInvalid {
                        Text("Enter a valid mobile number. Use a leading + for international numbers.")
                            .foregroundStyle(.red)
                    }
                    if emailIsInvalid {
                        Text("Enter a valid email address.")
                            .foregroundStyle(.red)
                    }
                    Text("Mobile number is needed to send by SMS, email to send by email. You can also add them later.")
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
