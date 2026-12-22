// SPDX-License-Identifier: GPL-3.0-or-later
//! Markdown normalization and rendering engine adapted from OneClient (Polyfrost/OneLauncher).
//! Normalizes mixed HTML/Markdown inputs (Modrinth & CurseForge) into clean CommonMark,
//! and renders them to styled, theme-compliant HTML for Qt Quick.

use std::ops::Range;
use pulldown_cmark::{Event, HeadingLevel, Options, Parser, Tag, TagEnd};

const BREAK: &str = "\u{e000}";
const BREAK_MARKDOWN: &str = "  \n";
const BREAK_IN_TABLE: &str = " ";

/// Normalize mixed HTML / Markdown input (such as Modrinth descriptions with embedded HTML
/// or CurseForge HTML-only descriptions) into standard CommonMark.
pub fn normalize_markdown(input: &str) -> String {
    let islands = html_islands(input);
    if islands.is_empty() {
        return input.to_owned();
    }

    let mut out = String::with_capacity(input.len());
    let mut cursor = 0;

    for island in islands {
        out.push_str(&input[cursor..island.range.start]);
        out.push_str(&convert(&input[island.range.clone()], &island));
        cursor = island.range.end;
    }
    out.push_str(&input[cursor..]);

    out
}

struct HtmlIsland {
    range: Range<usize>,
    block: bool,
    in_table: bool,
}

fn html_islands(input: &str) -> Vec<HtmlIsland> {
    let mut options = Options::empty();
    options.insert(Options::ENABLE_TABLES);

    let mut islands: Vec<HtmlIsland> = Vec::new();
    let mut tables = 0usize;

    for (event, range) in Parser::new_ext(input, options).into_offset_iter() {
        let block = match event {
            Event::Start(Tag::Table(_)) => {
                tables += 1;
                continue;
            }
            Event::End(TagEnd::Table) => {
                tables = tables.saturating_sub(1);
                continue;
            }
            Event::Html(_) => true,
            Event::InlineHtml(_) => false,
            _ => continue,
        };

        match islands.last_mut() {
            Some(last) if last.range.end >= range.start => {
                last.range.end = range.end;
                last.block |= block;
            }
            _ => islands.push(HtmlIsland {
                range,
                block,
                in_table: tables > 0,
            }),
        }
    }

    islands
}

fn convert(html: &str, island: &HtmlIsland) -> String {
    let markdown = match htmd::convert(&replace_iframes(&replace_break_tags(html))) {
        Ok(markdown) => markdown,
        Err(err) => {
            tracing::warn!("failed to convert an html block to markdown, keeping it as-is: {err}");
            return html.to_owned();
        }
    };

    let markdown = markdown.replace(
        BREAK,
        if island.in_table {
            BREAK_IN_TABLE
        } else {
            BREAK_MARKDOWN
        },
    );

    if !island.block {
        return markdown;
    }

    match markdown.trim() {
        "" => "\n\n".to_owned(),
        trimmed => format!("\n\n{trimmed}\n\n"),
    }
}

/// An iframe in a description (e.g. YouTube video showcase)
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Iframe {
    pub src: String,
    pub title: Option<String>,
}

pub fn iframes(html: &str) -> Vec<Iframe> {
    scan_iframes(html)
        .into_iter()
        .filter_map(|found| found.iframe)
        .collect()
}

struct IframeSpan {
    range: Range<usize>,
    iframe: Option<Iframe>,
}

fn scan_iframes(html: &str) -> Vec<IframeSpan> {
    let lower = html.to_ascii_lowercase();
    let mut found = Vec::new();
    let mut cursor = 0;

    while let Some(offset) = lower[cursor..].find("<iframe") {
        let start = cursor + offset;
        let after_name = start + "<iframe".len();
        if !html[after_name..]
            .chars()
            .next()
            .is_some_and(|c| c.is_ascii_whitespace() || c == '>' || c == '/')
        {
            cursor = after_name;
            continue;
        }

        let Some(tag_end) = tag_end(html, after_name) else {
            break;
        };

        let end = match lower[tag_end..].find("</iframe") {
            Some(close) => match lower[tag_end + close..].find('>') {
                Some(gt) => tag_end + close + gt + 1,
                None => tag_end,
            },
            None => tag_end,
        };

        let attrs = &html[after_name..tag_end - 1];
        found.push(IframeSpan {
            range: start..end,
            iframe: attribute(attrs, "src")
                .and_then(|src| web_url(&src))
                .map(|src| Iframe {
                    src,
                    title: attribute(attrs, "title").filter(|title| !title.trim().is_empty()),
                }),
        });
        cursor = end;
    }

    found
}

fn tag_end(html: &str, from: usize) -> Option<usize> {
    let mut quote = None;

    for (offset, c) in html[from..].char_indices() {
        match (quote, c) {
            (None, '"' | '\'') => quote = Some(c),
            (Some(open), c) if c == open => quote = None,
            (None, '>') => return Some(from + offset + 1),
            _ => {}
        }
    }

    None
}

fn attribute(attrs: &str, name: &str) -> Option<String> {
    let lower = attrs.to_ascii_lowercase();
    let mut from = 0;

    while let Some(offset) = lower[from..].find(name) {
        let start = from + offset;
        let end = start + name.len();
        from = end;

        let boundary = attrs[..start]
            .chars()
            .next_back()
            .is_none_or(|c| c.is_ascii_whitespace() || c == '"' || c == '\'');
        if !boundary {
            continue;
        }

        let Some(rest) = attrs[end..].trim_start().strip_prefix('=') else {
            continue;
        };
        let rest = rest.trim_start();

        let value = match rest.chars().next() {
            Some(quote @ ('"' | '\'')) => {
                let inner = &rest[1..];
                &inner[..inner.find(quote)?]
            }
            Some(_) => {
                &rest[..rest
                    .find(|c: char| c.is_ascii_whitespace())
                    .unwrap_or(rest.len())]
            }
            None => return None,
        };

        return Some(decode_entities(value));
    }

    None
}

fn decode_entities(value: &str) -> String {
    value
        .replace("&quot;", "\"")
        .replace("&#39;", "'")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&amp;", "&")
}

fn encode_entities(value: &str) -> String {
    value
        .replace('&', "&amp;")
        .replace('"', "&quot;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}

fn web_url(src: &str) -> Option<String> {
    let src = src.trim();
    let absolute = match src.strip_prefix("//") {
        Some(rest) => format!("https://{rest}"),
        None => src.to_owned(),
    };

    let url = url::Url::parse(&absolute).ok()?;
    (matches!(url.scheme(), "http" | "https") && url.host_str().is_some()).then(|| url.to_string())
}

fn replace_iframes(html: &str) -> String {
    let mut out = String::with_capacity(html.len());
    let mut cursor = 0;

    for found in scan_iframes(html) {
        out.push_str(&html[cursor..found.range.start]);
        if let Some(iframe) = found.iframe {
            let label = iframe.title.as_deref().unwrap_or(&iframe.src);
            out.push_str(&format!(
                "<a href=\"{}\">{}</a>",
                encode_entities(&iframe.src),
                encode_entities(label)
            ));
        }
        cursor = found.range.end;
    }
    out.push_str(&html[cursor..]);

    out
}

fn replace_break_tags(html: &str) -> String {
    let mut out = String::with_capacity(html.len());
    let mut rest = html;

    while let Some(open) = rest.find('<') {
        let Some(close) = rest[open..].find('>').map(|end| open + end) else {
            break;
        };

        out.push_str(&rest[..open]);
        if is_break_tag(&rest[open + 1..close]) {
            out.push_str(BREAK);
        } else {
            out.push_str(&rest[open..=close]);
        }
        rest = &rest[close + 1..];
    }

    out.push_str(rest);
    out
}

fn is_break_tag(tag: &str) -> bool {
    let tag = tag.trim_end_matches('/');
    let name = tag
        .split_once(|c: char| c.is_ascii_whitespace())
        .map_or(tag, |(name, _)| name);

    name.eq_ignore_ascii_case("br")
}

/// Detect whether an image URL / alt text indicates a small badge, shield, or button
fn is_badge_image(url: &str, alt: &str) -> bool {
    let u = url.to_ascii_lowercase();
    let a = alt.to_ascii_lowercase();
    u.contains("shields.io")
        || u.contains("badge")
        || u.contains("badgen.net")
        || u.ends_with(".svg")
        || u.contains("cf.way2muchnoise.eu")
        || u.contains("modrinth.com/badge")
        || a.contains("badge")
        || a.contains("button")
        || a.contains("available on")
        || a.contains("discord")
        || a.contains("coffee")
        || a.contains("donate")
        || a.contains("patreon")
        || a.contains("download")
        || a.contains("sponsor")
}

/// Convert normalized Markdown into styled HTML ready for Qt Quick's RichText engine.
pub fn render_markdown_to_html(input: &str) -> String {
    let normalized = normalize_markdown(input);

    let mut options = Options::empty();
    options.insert(Options::ENABLE_TABLES);
    options.insert(Options::ENABLE_STRIKETHROUGH);
    options.insert(Options::ENABLE_TASKLISTS);
    options.insert(Options::ENABLE_HEADING_ATTRIBUTES);

    let parser = Parser::new_ext(&normalized, options);
    let mut html_out = String::with_capacity(normalized.len() * 2);

    let mut in_table = false;
    let mut in_table_head = false;
    let mut in_table_row = false;
    let mut in_table_cell = false;
    let mut in_blockquote = false;
    let mut in_code_block = false;
    let mut in_link = false;
    let mut link_url = String::new();
    let mut current_img_alt = String::new();
    let mut current_img_url = String::new();
    let mut in_img = false;

    for event in parser {
        match event {
            Event::Start(tag) => match tag {
                Tag::Paragraph => {
                    if !in_blockquote {
                        html_out.push_str("<p style=\"margin-top: 6px; margin-bottom: 14px; line-height: 1.55;\">");
                    }
                }
                Tag::Heading { level, .. } => {
                    let (size, border) = match level {
                        HeadingLevel::H1 => ("26px", "border-bottom: 1px solid rgba(255, 255, 255, 0.15); padding-bottom: 6px;"),
                        HeadingLevel::H2 => ("22px", "border-bottom: 1px solid rgba(255, 255, 255, 0.12); padding-bottom: 4px;"),
                        HeadingLevel::H3 => ("18px", ""),
                        HeadingLevel::H4 => ("16px", ""),
                        HeadingLevel::H5 => ("14px", ""),
                        HeadingLevel::H6 => ("12px", ""),
                    };
                    html_out.push_str(&format!(
                        "<h{} style=\"font-size: {}; font-weight: bold; margin-top: 20px; margin-bottom: 8px; {}\">",
                        level as u8, size, border
                    ));
                }
                Tag::BlockQuote(_) => {
                    in_blockquote = true;
                    html_out.push_str("<table width=\"100%\" cellpadding=\"8\" cellspacing=\"0\" style=\"margin: 12px 0;\"><tr><td style=\"border-left: 4px solid #FFB4A9; padding-left: 12px; font-style: italic; color: #D0C3C2;\">");
                }
                Tag::CodeBlock(_) => {
                    in_code_block = true;
                    html_out.push_str("<table width=\"100%\" bgcolor=\"#252122\" cellpadding=\"12\" cellspacing=\"0\" style=\"margin: 14px 0; border: 1px solid #453A3B; border-radius: 6px;\"><tr><td><pre style=\"font-family: monospace; font-size: 12px; margin: 0; white-space: pre-wrap;\">");
                }
                Tag::List(start) => {
                    match start {
                        Some(num) => html_out.push_str(&format!("<ol start=\"{}\" style=\"margin-top: 6px; margin-bottom: 14px; padding-left: 24px;\">", num)),
                        None => html_out.push_str("<ul style=\"margin-top: 6px; margin-bottom: 14px; padding-left: 24px;\">"),
                    }
                }
                Tag::Item => {
                    html_out.push_str("<li style=\"margin-bottom: 4px;\">");
                }
                Tag::Table(_) => {
                    in_table = true;
                    html_out.push_str("<table width=\"100%\" cellpadding=\"8\" cellspacing=\"0\" style=\"margin: 14px 0; border: 1px solid #453A3B; border-radius: 6px;\">");
                }
                Tag::TableHead => {
                    in_table_head = true;
                    html_out.push_str("<thead><tr bgcolor=\"#2E2829\">");
                }
                Tag::TableRow => {
                    in_table_row = true;
                    html_out.push_str("<tr>");
                }
                Tag::TableCell => {
                    in_table_cell = true;
                    if in_table_head {
                        html_out.push_str("<th style=\"font-weight: bold; border-bottom: 1px solid #453A3B; text-align: left; padding: 8px;\">");
                    } else {
                        html_out.push_str("<td style=\"border-bottom: 1px solid #453A3B; padding: 8px;\">");
                    }
                }
                Tag::Emphasis => html_out.push_str("<i>"),
                Tag::Strong => html_out.push_str("<b>"),
                Tag::Strikethrough => html_out.push_str("<s>"),
                Tag::Link { dest_url, .. } => {
                    in_link = true;
                    link_url = dest_url.to_string();
                    html_out.push_str(&format!("<a href=\"{}\" style=\"color: #FFB4A9; text-decoration: none; font-weight: bold;\">", encode_entities(&dest_url)));
                }
                Tag::Image { dest_url, title, .. } => {
                    in_img = true;
                    current_img_url = dest_url.to_string();
                    current_img_alt = title.to_string();
                }
                _ => {}
            },
            Event::End(tag) => match tag {
                TagEnd::Paragraph => {
                    if !in_blockquote {
                        html_out.push_str("</p>");
                    }
                }
                TagEnd::Heading(level) => {
                    html_out.push_str(&format!("</h{}>", level as u8));
                }
                TagEnd::BlockQuote(_) => {
                    in_blockquote = false;
                    html_out.push_str("</td></tr></table>");
                }
                TagEnd::CodeBlock => {
                    in_code_block = false;
                    html_out.push_str("</pre></td></tr></table>");
                }
                TagEnd::List(is_ordered) => {
                    if is_ordered {
                        html_out.push_str("</ol>");
                    } else {
                        html_out.push_str("</ul>");
                    }
                }
                TagEnd::Item => {
                    html_out.push_str("</li>");
                }
                TagEnd::Table => {
                    in_table = false;
                    html_out.push_str("</table>");
                }
                TagEnd::TableHead => {
                    in_table_head = false;
                    html_out.push_str("</tr></thead>");
                }
                TagEnd::TableRow => {
                    in_table_row = false;
                    html_out.push_str("</tr>");
                }
                TagEnd::TableCell => {
                    in_table_cell = false;
                    if in_table_head {
                        html_out.push_str("</th>");
                    } else {
                        html_out.push_str("</td>");
                    }
                }
                TagEnd::Emphasis => html_out.push_str("</i>"),
                TagEnd::Strong => html_out.push_str("</b>"),
                TagEnd::Strikethrough => html_out.push_str("</s>"),
                TagEnd::Link => {
                    in_link = false;
                    html_out.push_str("</a>");
                }
                TagEnd::Image => {
                    in_img = false;
                    let is_badge = is_badge_image(&current_img_url, &current_img_alt);
                    if is_badge {
                        html_out.push_str(&format!(
                            "<img src=\"{}\" height=\"26\" align=\"middle\" style=\"margin: 4px 6px;\" alt=\"{}\" />",
                            encode_entities(&current_img_url),
                            encode_entities(&current_img_alt)
                        ));
                    } else {
                        html_out.push_str(&format!(
                            "<div align=\"center\" style=\"margin: 16px 0;\"><img src=\"{}\" width=\"680\" style=\"border-radius: 8px;\" alt=\"{}\" /></div>",
                            encode_entities(&current_img_url),
                            encode_entities(&current_img_alt)
                        ));
                    }
                    current_img_url.clear();
                    current_img_alt.clear();
                }
                _ => {}
            },
            Event::Text(text) => {
                if in_img {
                    current_img_alt.push_str(&text);
                } else if in_code_block {
                    html_out.push_str(&encode_entities(&text));
                } else {
                    html_out.push_str(&encode_entities(&text));
                }
            }
            Event::Code(code) => {
                if in_img {
                    current_img_alt.push_str(&code);
                } else {
                    html_out.push_str(&format!(
                        "<code style=\"background-color: #2E2829; color: #FFB4A9; padding: 2px 6px; font-family: monospace; font-size: 12px; border-radius: 4px;\">{}</code>",
                        encode_entities(&code)
                    ));
                }
            }
            Event::SoftBreak => html_out.push(' '),
            Event::HardBreak => html_out.push_str("<br/>"),
            Event::Rule => html_out.push_str("<hr style=\"border: 0; border-top: 1px solid rgba(255, 255, 255, 0.15); margin: 20px 0;\" />"),
            _ => {}
        }
    }

    html_out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_leaves_plain_markdown_untouched() {
        let input = "# Title\n\nSome *text* with a [link](https://example.com).\n\n- a\n- b\n";
        assert_eq!(normalize_markdown(input), input);
    }

    #[test]
    fn test_converts_centered_header_block() {
        let out = normalize_markdown(
            "<p align=\"center\">\n<img src=\"banner.png\" alt=\"Banner\">\n</p>\n\nBody text here.",
        );
        assert!(out.contains("![Banner](banner.png)"), "{out}");
        assert!(!out.contains("<p"), "{out}");
    }

    #[test]
    fn test_sodium_modrinth_rendering() {
        let sodium_sample = r#"
Sodium is a powerful optimization mod.

<center>
  <img src="https://cdn.modrinth.com/data/banner.png" alt="Sodium Banner">
  <p></p>
</center>

[![Available on Fabric](https://cdn.modrinth.com/badge_fabric.png)](https://modrinth.com)

# Installation Guide

We recommend using [Fabric Loader](https://fabricmc.net) for best results.
"#;
        let html = render_markdown_to_html(sodium_sample);
        assert!(html.contains("<h1"));
        assert!(html.contains("Installation Guide"));
        assert!(html.contains("Fabric Loader"));
        assert!(html.contains("<img src=\"https://cdn.modrinth.com/badge_fabric.png\" height=\"26\""));
        assert!(html.contains("width=\"680\""));
    }
}
