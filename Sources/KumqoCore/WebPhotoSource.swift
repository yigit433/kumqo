import Foundation

/// A site whose public posts carry photos yt-dlp does not read. Returning nil leaves the link to the next reader.
protocol WebPhotoSource:Sendable {
    func handles(_ url:URL)->Bool
    func find(_ url:URL,fetch:WebPhotoFetch) async throws -> WebMediaInfo?
}
typealias WebPhotoFetch=@Sendable (URL) async throws -> (data:Data,url:URL)

enum WebPhotoSources {
    /// Asked before yt-dlp, which rejects these posts.
    static let posts:[any WebPhotoSource]=[BlueskyPhotos()]
    /// Asked only once yt-dlp has said that the page holds no video.
    static let page:any WebPhotoSource=PagePhotos()

    static func fetcher(_ session:URLSession)->WebPhotoFetch {
        { url in
            var request=URLRequest(url:url);request.timeoutInterval=20;request.setValue("text/html,application/json",forHTTPHeaderField:"Accept")
            let (bytes,response)=try await session.bytes(for:request)
            guard let http=response as? HTTPURLResponse,(200...299).contains(http.statusCode) else { bytes.task.cancel();throw KumqoError.failed("The page could not be read.") }
            var data=Data()
            // Page heads come first, so a very long page is cut rather than refused.
            for try await byte in bytes { data.append(byte);if data.count>=4_194_304 { bytes.task.cancel();break } }
            return (data,http.url ?? url)
        }
    }
    static func info(_ found:[(url:URL,width:Int?,height:Int?)],page:URL,title:String,site:String,skippedVideos:Int=0)->WebMediaInfo? {
        guard let first=found.first else { return nil }
        if found.count==1 { return WebMediaInfo(url:first.url,title:title,kind:.image,site:site,duration:nil,heights:[],direct:true,filename:nil,byteCount:nil,imageWidth:first.width,imageHeight:first.height) }
        let photos=found.prefix(50).enumerated().map { WebPhoto(id:$0.offset+1,url:$0.element.url,width:$0.element.width,height:$0.element.height) }
        return WebMediaInfo(url:page,title:title,kind:.image,site:site,duration:nil,heights:[],direct:false,filename:nil,byteCount:nil,photos:photos,skippedVideoCount:skippedVideos)
    }
}

struct BlueskyPhotos:WebPhotoSource {
    private func post(_ url:URL)->(author:String,id:String)? {
        let parts=url.path.split(separator:"/").map(String.init)
        guard ["bsky.app","www.bsky.app"].contains(url.host?.lowercased() ?? ""),parts.count==4,parts[0]=="profile",parts[2]=="post" else { return nil }
        return (parts[1],parts[3])
    }
    func handles(_ url:URL)->Bool { post(url) != nil }
    func find(_ url:URL,fetch:WebPhotoFetch) async throws -> WebMediaInfo? {
        guard let post=post(url),var address=URLComponents(string:"https://public.api.bsky.app/xrpc/app.bsky.feed.getPostThread") else { return nil }
        address.queryItems=[.init(name:"uri",value:"at://\(post.author)/app.bsky.feed.post/\(post.id)"),.init(name:"depth",value:"0"),.init(name:"parentHeight",value:"0")]
        guard let request=address.url else { return nil }
        return Self.parse(try await fetch(request).data,page:url)
    }
    static func parse(_ data:Data,page:URL)->WebMediaInfo? {
        guard let root=try? JSONSerialization.jsonObject(with:data) as? [String:Any],let post=(root["thread"] as? [String:Any])?["post"] as? [String:Any],
              let embed=post["embed"] as? [String:Any] else { return nil }
        // A quote post keeps its own photos one level down.
        let images=(embed["images"] ?? (embed["media"] as? [String:Any])?["images"]) as? [[String:Any]] ?? []
        let found=images.compactMap { image -> (url:URL,width:Int?,height:Int?)? in
            guard let text=image["fullsize"] as? String,let link=try? WebDownloadEngine.link(text),link.scheme=="https" else { return nil }
            return (link,nil,nil)
        }
        let text=((post["record"] as? [String:Any])?["text"] as? String ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
        return WebPhotoSources.info(found,page:page,title:text.isEmpty ? "Bluesky":String(text.prefix(300)),site:"Bluesky")
    }
}

/// The photos a public page offers for sharing (Open Graph), such as a Pinterest pin or a Tumblr post.
struct PagePhotos:WebPhotoSource {
    func handles(_ url:URL)->Bool { true }
    func find(_ url:URL,fetch:WebPhotoFetch) async throws -> WebMediaInfo? {
        let page=try await fetch(url)
        guard let info=Self.parse(page.data,page:page.url) else { return nil }
        guard info.direct,let original=Self.pinterestOriginal(info.url),(try? await fetch(original)) != nil else { return info }
        return WebPhotoSources.info([(original,nil,nil)],page:page.url,title:info.title,site:info.site)
    }
    /// Pinterest shares a 736-pixel copy; the original has the same path in another folder, when it is public.
    static func pinterestOriginal(_ url:URL)->URL? {
        var parts=url.path.split(separator:"/").map(String.init)
        guard url.host?.lowercased()=="i.pinimg.com",let size=parts.first,size.range(of:"^[0-9]+x",options:.regularExpression) != nil else { return nil }
        parts[0]="originals";return URL(string:"https://i.pinimg.com/"+parts.joined(separator:"/"))
    }
    static func parse(_ data:Data,page:URL)->WebMediaInfo? {
        let properties=WebMediaDragPayload.metaProperties(String(decoding:data,as:UTF8.self))
        func values(_ names:String...)->[String] { properties.filter { names.contains($0.name) }.map(\.content) }
        // A video's cover is not a photo post.
        guard values("og:video","og:video:url","og:video:secure_url").isEmpty,values("og:type").first?.hasPrefix("video") != true else { return nil }
        var seen=Set<URL>()
        let found=values("og:image","og:image:url").compactMap { text -> (url:URL,width:Int?,height:Int?)? in
            guard let link=URL(string:text,relativeTo:page).flatMap({ try? WebDownloadEngine.link($0.absoluteURL.absoluteString) }),seen.insert(link).inserted else { return nil }
            return (link,nil,nil)
        }
        let host=page.host ?? "Web"
        return WebPhotoSources.info(found,page:page,title:values("og:title").first.map { String($0.prefix(300)) } ?? host,site:values("og:site_name").first.map { String($0.prefix(60)) } ?? host)
    }
}
