import Foundation
struct InkText {
    let text:[UUID:String]
    enum Match {case exact,possible,none}
    func match(_ query:String,on id:UUID)->Match {
        guard !query.isEmpty,let body=text[id] else{return .none}
        if body.localizedStandardContains(query){return .exact}
        let letters=query.lowercased().filter{!$0.isWhitespace}
        guard letters.count>=3 else{return .none}
        let words=body.lowercased().split(separator:"\n")
        if words.contains(where:{String($0.filter{!$0.isWhitespace}).contains(letters)}) {return .exact}
        // Only words may have a one-letter recognition error. Never silently
        // conflate numbers or mathematical operators. Label all near matches.
        guard (4...32).contains(letters.count),letters.allSatisfy(\.isLetter) else{return .none}
        let need=Array(letters)
        for row in words {
            for item in row.split(whereSeparator:{!$0.isLetter}) where abs(item.count-need.count)<=1 {
                let word=Array(item)
                var i=0,j=0,edits=0
                while i<need.count && j<word.count {
                    if need[i]==word[j]{i+=1;j+=1;continue}
                    edits+=1
                    if edits>1 {break}
                    if need.count>=word.count {i+=1}
                    if need.count<=word.count {j+=1}
                }
                if edits+need.count-i+word.count-j==1 {return .possible}
            }
        }
        return .none
    }
}
