import SwiftUI

struct TutorAnswer: View {
    let text: String
    var body: some View {
        Text(verbatim:text).font(.body).lineSpacing(4).textSelection(.enabled)
            .fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("response")
    }
}
