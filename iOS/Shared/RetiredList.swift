/// Lists Fence no longer offers. Blocks saved with one keep its sites, so a lock doesn't let go.
enum RetiredList: String, CaseIterable {
    case social, news, email

    enum Key: String, CodingKey { case lists }

    var sites: [String] {
        switch self {
        case .social:
            ["instagram.com", "facebook.com", "tiktok.com", "youtube.com", "x.com", "twitter.com", "reddit.com", "snapchat.com",
             "threads.com", "threads.net", "pinterest.com", "linkedin.com", "twitch.tv", "netflix.com", "tumblr.com", "bsky.app",
             "youtu.be", "9gag.com"]
        case .news:
            ["news.google.com", "cnn.com", "bbc.com", "bbc.co.uk", "nytimes.com", "foxnews.com", "theguardian.com", "dailymail.co.uk",
             "news.yahoo.com", "washingtonpost.com", "spiegel.de", "bild.de", "ndtv.com", "onlinekhabar.com"]
        case .email:
            ["mail.google.com", "gmail.com", "outlook.live.com", "outlook.com", "mail.yahoo.com", "mail.proton.me", "gmx.net", "web.de"]
        }
    }
}
