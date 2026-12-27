import Foundation

/// One link of a recipe chain. Stored as data; RecipeActionFactory turns it into behavior.
public enum RecipeStep:Codable,Hashable,Sendable {
    /// Centered crop to width:height.
    case crop(width:Int,height:Int)
    /// Shrinks the longest edge to at most this many pixels; never enlarges.
    case resize(maxEdge:Int)
    case convert(format:String)
    case limitSize(bytes:Int64)
    case removeMetadata
}

public struct Recipe:Codable,Hashable,Identifiable,Sendable {
    public var id:String
    /// Built-in names are English source copy, translated for display. Custom names stay verbatim.
    public var name:String
    public var symbol:String
    public var steps:[RecipeStep]
    public init(id:String=UUID().uuidString,name:String,symbol:String="wand.and.stars",steps:[RecipeStep]) { self.id=id;self.name=name;self.symbol=symbol;self.steps=steps }
    public var isBuiltIn:Bool { Self.builtIns.contains{$0.id==id} }

    public static let builtIns:[Recipe]=[
        // Metadata goes last: earlier steps may carry it over into the file they write.
        Recipe(id:"builtin.web",name:"Ready for web",symbol:"globe",steps:[.resize(maxEdge:1920),.convert(format:"webp"),.limitSize(bytes:500_000),.removeMetadata]),
        Recipe(id:"builtin.email",name:"Fit for email",symbol:"envelope",steps:[.limitSize(bytes:10_000_000)]),
        Recipe(id:"builtin.privacy",name:"Clean private data",symbol:"hand.raised",steps:[.removeMetadata])
    ]
}
