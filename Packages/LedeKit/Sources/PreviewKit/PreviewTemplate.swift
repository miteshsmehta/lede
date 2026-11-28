import Foundation

enum PreviewTemplate {
    static func page(themeCSS: String) -> String {
        """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline' lede-asset:; img-src lede-asset: data:; font-src lede-asset: data:">
        <style id="katex">\(katexCSS)</style>
        <style id="base">\(baseCSS)</style>
        <style id="theme">\(themeCSS)</style>
        <script src="lede-asset://js/highlight.min.js"></script>
        </head>
        <body>
        <article id="content"></article>
        <script>\(script)</script>
        </body>
        </html>
        """
    }

    static let baseCSS: String = {
        guard let url = Bundle.module.url(forResource: "base", withExtension: "css"),
              let css = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return css
    }()

    /// KaTeX's stylesheet, with fonts served from `lede-asset://fonts/`.
    static let katexCSS: String = {
        guard let url = Bundle.module.url(forResource: "katex.min", withExtension: "css", subdirectory: "Web"),
              let css = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return css
    }()

    /// Page logic: content/theme updates, code highlighting, and lazily loaded Mermaid.
    static let script = """
    (() => {
      const content = document.getElementById('content');
      const darkQuery = matchMedia('(prefers-color-scheme: dark)');
      let mermaidLoad = null;
      let katexLoad = null;
      let rendering = Promise.resolve();
      let generation = 0;

      function loadScript(name) {
        return new Promise((resolve, reject) => {
          const script = document.createElement('script');
          script.src = 'lede-asset://js/' + name;
          script.onload = resolve;
          script.onerror = reject;
          document.head.appendChild(script);
        });
      }

      function cssVar(name) {
        return getComputedStyle(document.documentElement).getPropertyValue(name).trim();
      }

      function highlightCode(root) {
        if (!window.hljs) return;
        root.querySelectorAll('pre code[class*="language-"]:not(.language-mermaid):not(.language-math)').forEach((el) => {
          try { hljs.highlightElement(el); } catch (e) { console.error(e); }
        });
      }

      function resolveImages(root) {
        root.querySelectorAll('img').forEach((img) => {
          const src = img.getAttribute('src');
          if (!src || /^[a-z][a-z0-9+.-]*:/i.test(src) || src.startsWith('/') || src.startsWith('#')) return;
          img.addEventListener('error', () => img.classList.add('missing'), { once: true });
          img.src = 'lede-asset://doc/' + src.replace(/^\\.\\//, '');
        });
      }

      function markTasks(root) {
        root.querySelectorAll('li > input[type="checkbox"]').forEach((box) => box.parentElement.classList.add('task'));
      }

      // Heading ids so in-document links like [Setup](#setup) work, GitHub-style.
      function slugHeadings(root) {
        const seen = {};
        root.querySelectorAll('h1, h2, h3, h4, h5, h6').forEach((heading) => {
          if (heading.id) return;
          const slug = heading.textContent.trim().toLowerCase()
            .replace(/[^\\p{L}\\p{N}\\s_-]/gu, '').replace(/\\s+/g, '-');
          if (!slug) return;
          const count = seen[slug] || 0;
          seen[slug] = count + 1;
          heading.id = count ? slug + '-' + count : slug;
        });
      }

      // Scroll sync: top-level blocks carry their source lines (data-line, data-end exclusive).
      let blocks = [];
      let ignoreScrollUntil = 0;

      function spans() {
        return blocks.map((el) => {
          const top = el.getBoundingClientRect().top + window.scrollY;
          return { start: +el.dataset.line, end: +el.dataset.end, top, bottom: top + el.offsetHeight };
        });
      }

      function yForLine(line) {
        const s = spans();
        if (!s.length) return 0;
        for (let i = 0; i < s.length; i++) {
          const b = s[i];
          if (line >= b.end) continue;
          if (line >= b.start) return b.top + (line - b.start) / Math.max(1, b.end - b.start) * (b.bottom - b.top);
          const prev = s[i - 1];
          const gapLine = prev ? prev.end : 1, gapTop = prev ? prev.bottom : 0;
          return gapTop + (line - gapLine) / Math.max(1, b.start - gapLine) * (b.top - gapTop);
        }
        return s[s.length - 1].bottom;
      }

      function lineForY(y) {
        const s = spans();
        if (!s.length) return 1;
        for (let i = 0; i < s.length; i++) {
          const b = s[i];
          if (y >= b.bottom) continue;
          if (y >= b.top) return b.start + (y - b.top) / Math.max(1, b.bottom - b.top) * (b.end - b.start);
          const prev = s[i - 1];
          const gapLine = prev ? prev.end : 1, gapTop = prev ? prev.bottom : 0;
          return gapLine + (y - gapTop) / Math.max(1, b.top - gapTop) * (b.start - gapLine);
        }
        return s[s.length - 1].end;
      }

      let scrollQueued = false;
      window.addEventListener('scroll', () => {
        if (performance.now() < ignoreScrollUntil || scrollQueued) return;
        scrollQueued = true;
        requestAnimationFrame(() => {
          scrollQueued = false;
          const view = window.innerHeight;
          window.webkit?.messageHandlers?.lede?.postMessage({
            type: 'scroll',
            line: lineForY(window.scrollY),
            reading: lineForY(window.scrollY + view * 0.3),
            atEnd: window.scrollY + view >= document.documentElement.scrollHeight - 4,
          });
        });
      }, { passive: true });

      function collectDiagrams(root) {
        root.querySelectorAll('pre > code.language-mermaid').forEach((code) => {
          const figure = document.createElement('figure');
          figure.className = 'diagram';
          figure.dataset.source = code.textContent;
          if (code.parentElement.dataset.line) {
            figure.dataset.line = code.parentElement.dataset.line;
            figure.dataset.end = code.parentElement.dataset.end;
          }
          code.parentElement.replaceWith(figure);
        });
        return root.querySelectorAll('figure.diagram');
      }

      // Mermaid sizes edge-label backgrounds from its own text measurement, which can run short for
      // some bundled fonts; refit them to the rendered text so connector lines don't cross the label.
      function fitEdgeLabels(figure) {
        figure.querySelectorAll('.edgeLabel').forEach((label) => {
          const rect = label.querySelector('rect');
          const text = label.querySelector('text');
          if (!rect || !text) return;
          const box = text.getBBox();
          if (!box.width) return;
          rect.setAttribute('x', box.x - 4);
          rect.setAttribute('y', box.y);
          rect.setAttribute('width', box.width + 8);
          rect.setAttribute('height', box.height);
        });
      }

      // Math: $…$ / $$…$$ arrive as span.math[data-tex]; ```math fences become display math too.
      async function renderMath(root) {
        root.querySelectorAll('pre > code.language-math').forEach((code) => {
          const span = document.createElement('span');
          span.className = 'math display';
          span.dataset.tex = code.textContent;
          const pre = code.parentElement;
          const p = document.createElement('p');
          if (pre.dataset.line) { p.dataset.line = pre.dataset.line; p.dataset.end = pre.dataset.end; }
          p.appendChild(span);
          pre.replaceWith(p);
        });
        const spans = root.querySelectorAll('span.math[data-tex]');
        if (!spans.length) return;
        if (!katexLoad) katexLoad = loadScript('katex.min.js');
        try { await katexLoad; } catch (e) { console.error('KaTeX failed to load', e); return; }
        spans.forEach((span) => {
          if (span.dataset.rendered) return;
          try {
            katex.render(span.dataset.tex, span, {
              displayMode: span.classList.contains('display'),
              throwOnError: false,
              strict: 'ignore',
              trust: false,
              output: 'html',
            });
          } catch (e) {
            span.textContent = span.dataset.tex;
            span.classList.add('error');
          }
          span.dataset.rendered = '1';
        });
      }

      // Wide layout: tables and code blocks that don't fit the text measure break out to the wider
      // column (diagrams always may; they keep their natural size and stay centred).
      function markBreakouts() {
        const wide = document.body.classList.contains('wide');
        content.querySelectorAll(':scope > table, :scope > pre').forEach((el) => {
          el.classList.remove('breakout');
          if (!wide) return;
          if (el.tagName === 'TABLE') {
            el.style.width = 'max-content';
            const natural = el.offsetWidth;
            el.style.width = '';
            if (natural > content.clientWidth - 80) el.classList.add('breakout');
          } else if (el.scrollWidth > el.clientWidth + 1) {
            el.classList.add('breakout');
          }
        });
      }
      let resizeQueued = false;
      window.addEventListener('resize', () => {
        if (resizeQueued) return;
        resizeQueued = true;
        requestAnimationFrame(() => { resizeQueued = false; markBreakouts(); });
      });

      // Mermaid's neo look strokes nodes with a gradient via [data-look="neo"].node rect, which outranks
      // these selectors; !important keeps the outline a single accent colour.
      const diagramCSS = `
        * { filter: none !important; }
        .node rect, .node .label-container, rect.actor, rect.note, .cluster rect,
        rect.labelBox, .classGroup rect, .stateGroup rect, .er.entityBox, rect.task {
          rx: 6px; ry: 6px;
        }
        .node rect:not(.background), .node polygon, .node circle, .node ellipse, .node path, rect.actor, rect.note,
        .cluster rect, .classGroup rect, .er.entityBox { stroke-width: 1.25px; stroke: var(--accent) !important; }
        .actor-line, line.actor-line { stroke-width: 1px; stroke-dasharray: 3 4; }
        .activation0, .activation1, .activation2 { rx: 2px; ry: 2px; }
        .flowchart-link, .messageLine0, .messageLine1, .relation, .transition { stroke-width: 1.25px; }
      `;

      async function renderDiagrams() {
        const figures = content.querySelectorAll('figure.diagram');
        if (!figures.length) return;
        const myGeneration = generation;
        if (!mermaidLoad) mermaidLoad = loadScript('mermaid.min.js');
        try { await mermaidLoad; } catch (e) { console.error('Mermaid failed to load', e); return; }
        if (myGeneration !== generation) return;

        mermaid.initialize({
          startOnLoad: false,
          suppressErrorRendering: true,
          securityLevel: 'strict',
          theme: 'base',
          fontFamily: cssVar('--font-heading'),
          // SVG text labels: measured with getBBox, so they never clip and page prose CSS can't reach them.
          htmlLabels: false,
          flowchart: { htmlLabels: false, padding: 14 },
          sequence: { actorMargin: 64, boxMargin: 12, messageMargin: 36, mirrorActors: true },
          // One shape language for every diagram type (Mermaid's defaults differ per type): soft 6px
          // corners, one-colour hairline outlines, no shadows.
          themeCSS: diagramCSS,
          themeVariables: {
            darkMode: darkQuery.matches,
            background: cssVar('--bg'),
            fontFamily: cssVar('--font-heading'),
            primaryColor: cssVar('--code-bg'),
            primaryTextColor: cssVar('--heading'),
            primaryBorderColor: cssVar('--accent'),
            secondaryColor: cssVar('--bg'),
            tertiaryColor: cssVar('--code-bg'),
            lineColor: cssVar('--muted'),
            edgeLabelBackground: cssVar('--bg'),
            activationBkgColor: cssVar('--code-bg'),
            activationBorderColor: cssVar('--accent'),
            textColor: cssVar('--text'),
            noteBkgColor: cssVar('--code-bg'),
            noteTextColor: cssVar('--text'),
            noteBorderColor: cssVar('--border'),
          },
        });

        let index = 0;
        for (const figure of figures) {
          if (myGeneration !== generation) return;
          const id = 'lede-diagram-' + myGeneration + '-' + index++;
          try {
            const { svg } = await mermaid.render(id, figure.dataset.source);
            if (myGeneration !== generation) return;
            figure.innerHTML = svg;
            fitEdgeLabels(figure);
            figure.classList.remove('error');
          } catch (e) {
            // Mermaid can leave its temporary render container in <body> when parsing fails.
            document.getElementById('d' + id)?.remove();
            figure.classList.add('error');
            figure.textContent = 'Diagram error: ' + (e && e.message ? e.message : e);
          }
        }
      }

      window.lede = {
        setContent(html) {
          generation += 1;
          content.innerHTML = html;
          markTasks(content);
          slugHeadings(content);
          resolveImages(content);
          highlightCode(content);
          collectDiagrams(content);
          const math = renderMath(content);
          markBreakouts();
          blocks = Array.from(content.querySelectorAll(':scope > [data-line]'));
          rendering = Promise.all([math, renderDiagrams()]);
        },
        /// Resolves once math, diagrams and fonts have finished (used before export and printing).
        async settle() {
          await rendering;
          await document.fonts.ready;
          // A timer, not requestAnimationFrame: the export renders in an offscreen window, where
          // WebKit doesn't run animation frames, so a frame callback would never come.
          await new Promise((resolve) => setTimeout(resolve, 30));
          markBreakouts();
        },
        /// A standalone copy of the rendered page: no scripts, plus the font families actually used.
        exportPage(title) {
          const root = document.documentElement.cloneNode(true);
          root.querySelectorAll('script, meta[http-equiv]').forEach((el) => el.remove());
          const head = root.querySelector('head');
          const titleEl = document.createElement('title');
          titleEl.textContent = title;
          head.prepend(titleEl);
          const viewport = document.createElement('meta');
          viewport.name = 'viewport';
          viewport.content = 'width=device-width, initial-scale=1';
          head.prepend(viewport);
          const families = [...document.fonts].filter((f) => f.status === 'loaded').map((f) => f.family.replace(/["']/g, ''));
          return { html: '<!doctype html>\\n' + root.outerHTML, families: [...new Set(families)] };
        },
        setTheme(css) {
          document.getElementById('theme').textContent = css;
          generation += 1;
          renderDiagrams();
        },
        setLayout(name) {
          document.body.classList.toggle('full-width', name === 'full');
          document.body.classList.toggle('wide', name === 'wide');
          markBreakouts();
        },
        /// Selects and scrolls to the next (or previous) match and returns how many matches there are.
        find(query, backwards) {
          const selection = window.getSelection();
          if (!query) { selection.removeAllRanges(); return 0; }
          const text = content.innerText.toLowerCase();
          const needle = query.toLowerCase();
          let count = 0;
          for (let i = text.indexOf(needle); i !== -1; i = text.indexOf(needle, i + needle.length)) count++;
          // No match: drop the previous match's highlight so it doesn't look found.
          if (!count) { selection.removeAllRanges(); return 0; }
          if (count && !window.find(query, false, backwards, true, false, false, false)) {
            selection.removeAllRanges();
            window.find(query, false, backwards, true, false, false, false);
          }
          const node = selection.rangeCount ? selection.getRangeAt(0).startContainer.parentElement : null;
          node?.scrollIntoView({ block: 'center', behavior: 'smooth' });
          return count;
        },
        scrollToLine(line, animated) {
          // Ignore the scroll events this causes so they aren't reported back to the editor.
          ignoreScrollUntil = performance.now() + (animated ? 800 : 150);
          const top = Math.max(0, yForLine(line) - (animated ? 24 : 0));
          window.scrollTo({ top, behavior: animated ? 'smooth' : 'instant' });
        },
        setScale(scale) { document.documentElement.style.setProperty('--scale', String(scale)); },
        reloadImages() {
          content.querySelectorAll('img').forEach((img) => {
            if (img.src.startsWith('lede-asset://doc/')) { const src = img.src; img.src = ''; img.src = src; }
          });
        },
      };

      darkQuery.addEventListener('change', () => { generation += 1; renderDiagrams(); });
    })();
    """
}
