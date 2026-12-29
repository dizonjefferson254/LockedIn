# LockedIn — resource link and free-access audit

Audit date: 2026-12-29

These are the 18 resource destinations referenced by the 180-day curriculum. The free-access assessment is limited to the linked learning material; it does not claim that every service, optional lab, certification, premium feature, or third-party tool on a platform is free.

| Resource | Exact destination used by the app | Free-access finding | Boundaries / caveats |
|---|---|---|---|
| Ubuntu command-line tutorial | https://ubuntu.com/os/docs/latest/tutorial/learn-the-command-line/the-linux-command-line-for-beginners/ | Public official beginner tutorial; no paid enrollment required. | Reading tutorial and practicing basic commands locally are free. |
| OverTheWire Bandit | https://overthewire.org/wargames/bandit/ | Public beginner wargame page. | Use its own game environment only. |
| Cisco Introduction to Cybersecurity | https://www.netacad.com/courses/introduction-to-cybersecurity?courseLang=en-US | Official listing marks it Free, Beginner and Self-paced. | The course is free; do not purchase optional certification products. |
| Cisco Networking Basics | https://www.netacad.com/courses/networking-basics/how-routers-work?courseLang=en-US | Official listing marks it Free, Beginner and Self-paced. | The course listing includes 13 labs; no paid certification is required. |
| TryHackMe free rooms | https://tryhackme.com/free-rooms | Official page lists 650+ free content rooms. | The app points to the free-room directory only. Follow the platform's current age/content rules and use only platform-assigned rooms. |
| PortSwigger Web Security Academy | https://portswigger.net/web-security | Official Academy describes all Academy training as 100% free. | Burp Suite Community Edition can be used for free; Professional is not required for the Academy's free labs. |
| CyLab Security Academy | https://learn.cylabacademy.org/get-started | Official start page says self-paced content is always free; this is the current portal associated with picoCTF. | Events/classrooms are optional; the self-paced content is the free route. |
| Cloudflare Learning Center — DNS | https://www.cloudflare.com/learning/dns/what-is-dns/ | Public educational article. | Reading is free; no Cloudflare account or paid product is needed. |
| Microsoft Learn — Python fundamentals | https://learn.microsoft.com/en-us/training/paths/get-started-with-python-fundamentals/ | Official beginner learning path; Microsoft Learn training is free. | Course content is free; no paid certification is required. |
| MDN Learn Web Development | https://developer.mozilla.org/en-US/docs/Learn_web_development | Public beginner learning resource. | Reading and skill challenges are free; avoid third-party optional paid courses linked from MDN. |
| CISA Secure Our World | https://www.cisa.gov/secure-our-world | CISA's official awareness program states that public educational resources are available at no cost. | The automated page reader could not parse the main HTML page; official CISA supporting material confirms no cost for program resources. |
| NIST Cybersecurity Framework | https://www.nist.gov/cyberframework | Public NIST framework and supporting guidance. | Public reference material; no paid account or course required. |
| MITRE ATT&CK | https://attack.mitre.org/ | Public knowledge base and references. | Public information resource; no paid training required. |
| Wireshark documentation | https://www.wireshark.org/docs/ | Public documentation; Wireshark itself is free/open-source under GPLv2. | Optional third-party training/certifications are not part of the curriculum. |
| OWASP Top 10 | https://owasp.org/www-project-top-ten/ | Public OWASP project and documentation. | Free to read; use the documentation, not paid third-party courses. |
| Pro Git book | https://git-scm.com/book/en/v2 | Complete online book is available free under CC BY-NC-SA 3.0. | Printed editions may cost money; the app links to the free online version. |
| Microsoft Learn — security training catalogue | https://learn.microsoft.com/en-us/training/browse/?terms=security | Microsoft Learn training content is free. | Some hands-on modules may assume access to a cloud subscription; do not create paid services or start paid trials for this curriculum. Read the free material and skip exercises requiring paid resources. |
| Linux Journey (LabEx-maintained) | https://labex.io/linuxjourney | Official page says Linux Journey lessons are free, with no cost or sign-up required. | Optional LabEx add-ons are not required; use the free Linux Journey lessons. |

## Scope of verification

The pages above were opened or searched against their official domains during this audit. A page reader returned an internal parsing error for the CISA page, and JavaScript-driven Cisco/CyLab pages were not fully readable via the text reader; official search results and official supporting pages were used to confirm the course/free statements. An inaccessible text extraction is not the same as a broken browser link, but this tool cannot guarantee each page will remain online or load on every network.

## Not linked in the app

One item from the original shortlist was left out because its terms require parent/legal-guardian agreement for under-18 users. No sign-up or access path is provided for it.


## Direct destination check (December 29, 2026)

All 18 exact HTTPS destinations embedded in `assets/curriculum.json` were opened in the browser audit. Thirteen returned readable page content (Ubuntu, OverTheWire, TryHackMe, PortSwigger, Cloudflare, Microsoft Python training, MDN, NIST, MITRE ATT&CK, Wireshark docs, OWASP, Pro Git and Linux Journey). The two Cisco course pages and CyLab start page loaded as JavaScript-driven/empty shells in the text reader; their official course/search listings were used for the free-status checks. Microsoft Learn's security catalogue likewise returned no readable body text, so its official Learn FAQ was used for the free-training claim; modules that require a paid cloud subscription are explicitly excluded. The CISA page returned an internal error from the browser reader; official CISA supporting material confirms the awareness resources are available at no cost, but that single page could not be directly inspected by this tool. A browser-reader failure is not proof the website is offline.

The current live pages specifically state that TryHackMe has 650+ free rooms and distinguishes premium learning paths, PortSwigger says the Academy is 100% free, Linux Journey says its lessons are free with no sign-up, and OWASP says its resources are free and open to everyone.
