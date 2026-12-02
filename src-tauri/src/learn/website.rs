//! Capture one public HTML page as inert, line-addressable text.
use super::{fetch, models::WebsiteInfo};
use dom_query::Document;
use reqwest::{redirect::Policy, Url};
use sha2::{Digest, Sha256};
use std::{
    net::{IpAddr, SocketAddr},
    time::Duration,
};

const MAX_PAGE_BYTES: usize = 2 * 1024 * 1024;

pub fn public_url(value: &str) -> Result<Url, String> {
    let mut url = Url::parse(value.trim()).map_err(|_| "Invalid website URL")?;
    let host = url.domain().ok_or("Use a public website hostname")?;
    if url.scheme() != "https"
        || !url.username().is_empty()
        || url.password().is_some()
        || url.port().is_some()
        || !host.contains('.')
        || host.ends_with('.')
        || host.ends_with(".local")
        || host.ends_with(".localhost")
        || value.len() > 4096
    {
        return Err("Use a public HTTPS page without credentials or a custom port".into());
    }
    url.set_fragment(None);
    Ok(url)
}

// Use a verified public IPv4 address for the connection as well as the lookup.
fn public_ipv4(ip: IpAddr) -> bool {
    let IpAddr::V4(ip) = ip else { return false };
    let [a, b, c, _] = ip.octets();
    !(ip.is_private()
        || ip.is_loopback()
        || ip.is_link_local()
        || ip.is_documentation()
        || a == 0
        || a >= 224
        || (a == 100 && (64..128).contains(&b))
        || (a == 198 && matches!(b, 18 | 19))
        || (a == 192 && (b == 0 || (b == 88 && c == 99))))
}

fn proxy_dns_address(addr: &SocketAddr) -> bool {
    matches!(addr.ip(),IpAddr::V4(ip) if matches!(ip.octets(),[198,18|19,_,_]))
}

async fn public_addresses(host: &str) -> Result<Vec<SocketAddr>, String> {
    let resolved: Vec<_> = tokio::net::lookup_host((host, 443))
        .await
        .map_err(|_| "Website DNS lookup failed")?
        .collect();
    let public: Vec<_> = resolved
        .iter()
        .copied()
        .filter(|a| public_ipv4(a.ip()))
        .collect();
    if !public.is_empty() {
        return Ok(public);
    }
    if resolved.is_empty() || !resolved.iter().all(proxy_dns_address) {
        return Err("Website has no public IPv4 address".into());
    }
    // Some local proxies return only benchmark-network aliases. Ask a fixed public
    // resolver for the hostname alone, then use the verified answer for TLS.
    #[derive(serde::Deserialize)]
    struct Answer {
        #[serde(rename = "type")]
        kind: u16,
        data: String,
    }
    #[derive(serde::Deserialize)]
    struct Dns {
        #[serde(default, rename = "Answer")]
        answers: Vec<Answer>,
    }
    let client = reqwest::Client::builder()
        .no_proxy()
        .redirect(Policy::none())
        .build()
        .map_err(|_| "Cannot create public DNS client")?;
    let mut resolver = Url::parse("https://1.1.1.1/dns-query").expect("fixed resolver URL");
    resolver
        .query_pairs_mut()
        .append_pair("name", host)
        .append_pair("type", "A");
    let mut response = client
        .get(resolver)
        .header("Accept", "application/dns-json")
        .send()
        .await
        .map_err(|_| "Cannot verify the public hostname behind proxy DNS")?
        .error_for_status()
        .map_err(|_| "Public DNS lookup failed")?;
    let mut bytes = Vec::new();
    while let Some(chunk) = response
        .chunk()
        .await
        .map_err(|_| "Public DNS lookup interrupted")?
    {
        if bytes.len() + chunk.len() > 64 * 1024 {
            return Err("Public DNS answer too large".into());
        }
        bytes.extend_from_slice(&chunk);
    }
    let dns: Dns = serde_json::from_slice(&bytes).map_err(|_| "Invalid public DNS answer")?;
    let addresses: Vec<_> = dns
        .answers
        .into_iter()
        .filter(|a| a.kind == 1)
        .filter_map(|a| a.data.parse::<IpAddr>().ok())
        .filter(|ip| public_ipv4(*ip))
        .map(|ip| SocketAddr::new(ip, 443))
        .collect();
    if addresses.is_empty() {
        Err("Website has no verified public IPv4 address".into())
    } else {
        Ok(addresses)
    }
}

pub async fn capture(value: &str) -> Result<(WebsiteInfo, String), String> {
    let _ = rustls::crypto::ring::default_provider().install_default();
    tokio::time::timeout(Duration::from_secs(30), async {
        let mut url = public_url(value)?;
        for _ in 0..5 {
            let host = url.domain().ok_or("Missing hostname")?;
            let addrs = public_addresses(host).await?;
            let client = reqwest::Client::builder()
                .no_proxy()
                .redirect(Policy::none())
                .resolve_to_addrs(host, &addrs)
                .user_agent("Loom-Learn/1")
                .build()
                .map_err(|_| "Cannot create website client")?;
            let mut response = client
                .get(url.clone())
                .send()
                .await
                .map_err(|_| "Cannot reach website over HTTPS")?;
            if response.status().is_redirection() {
                let location = response
                    .headers()
                    .get("location")
                    .and_then(|v| v.to_str().ok())
                    .ok_or("Invalid website redirect")?;
                url = public_url(
                    url.join(location)
                        .map_err(|_| "Invalid redirect URL")?
                        .as_str(),
                )?;
                continue;
            }
            if !response.status().is_success() {
                return Err(format!("Website returned HTTP {}", response.status()));
            }
            let mime = response
                .headers()
                .get("content-type")
                .and_then(|v| v.to_str().ok())
                .unwrap_or("")
                .split(';')
                .next()
                .unwrap_or("")
                .trim();
            if !matches!(mime, "text/html" | "application/xhtml+xml") {
                return Err("The website did not return HTML".into());
            }
            let mut bytes = Vec::new();
            while let Some(chunk) = response
                .chunk()
                .await
                .map_err(|_| "Website download interrupted")?
            {
                if bytes.len() + chunk.len() > MAX_PAGE_BYTES {
                    return Err("Website page exceeds 2 MiB".into());
                }
                bytes.extend_from_slice(&chunk);
            }
            return extract(&url, &String::from_utf8_lossy(&bytes));
        }
        Err("Too many website redirects".into())
    })
    .await
    .map_err(|_| "Website capture timed out".to_string())?
}

fn extract(url: &Url, html: &str) -> Result<(WebsiteInfo, String), String> {
    let doc = Document::from(html);
    doc.select("script,style,template,noscript,svg,iframe,[hidden],[aria-hidden=true]")
        .remove();
    let mut repositories = Vec::new();
    for link in doc.select("a[href]").iter() {
        let Some(href) = link.attr("href") else {
            continue;
        };
        let Ok(link) = url.join(&href) else { continue };
        if link.host_str() != Some("github.com")
            || !super::github::valid_full_name(link.path().trim_matches('/'))
        {
            continue;
        }
        if let Ok(repo) = fetch::parse_github_url(link.as_str()) {
            if !repositories.contains(&repo.url) {
                repositories.push(repo.url);
            }
        }
        if repositories.len() == 8 {
            break;
        }
    }
    let body = doc.select("body").formatted_text();
    let text: String = body
        .lines()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .collect::<Vec<_>>()
        .join("\n")
        .chars()
        .take(100_000)
        .collect();
    if text.trim().is_empty() {
        return Err("No readable page text; try the public documentation URL".into());
    }
    let version = format!("{:x}", Sha256::digest(text.as_bytes()));
    Ok((
        WebsiteInfo {
            url: url.to_string(),
            version,
            repositories,
            captured_at_ms: crate::models::now_ms(),
        },
        text,
    ))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn snapshot_is_inert_and_repo_candidates_come_from_page_links() {
        let url = public_url("https://example.org/docs#intro").unwrap();
        let (meta,text) = extract(&url,"<main><h1>Editor</h1><p>Read a file.</p><script>secret()</script><a href='https://github.com/abc/editor'>Source</a></main>").unwrap();
        assert!(text.contains("Read a file.") && !text.contains("secret"));
        assert_eq!(meta.repositories, ["https://github.com/abc/editor"]);
        assert_eq!(meta.url, "https://example.org/docs");
        for ip in [
            "127.0.0.1",
            "169.254.169.254",
            "192.168.1.2",
            "100.64.0.1",
            "::1",
        ] {
            assert!(!public_ipv4(ip.parse().unwrap()));
        }
        assert!(public_ipv4("1.1.1.1".parse().unwrap()));
        for invalid in [
            "http://example.org",
            "https://a:b@example.org",
            "https://127.1",
            "https://example.org:8443",
        ] {
            assert!(public_url(invalid).is_err());
        }
    }
}
