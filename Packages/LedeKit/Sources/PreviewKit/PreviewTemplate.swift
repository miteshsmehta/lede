import Foundation

enum PreviewTemplate {
    /// The page, with a fresh script nonce: only Lede's own scripts run, never inline handlers or
    /// scripts that arrive in a document's raw HTML.
    static func page(themeCSS: String, nonce: String = UUID().uuidString) -> String {
        """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'nonce-\(nonce)' lede-asset:; img-src lede-asset: data:; font-src lede-asset: data:">
        <style id="katex">\(katexCSS)</style>
        <style id="base">\(baseCSS)</style>
        <style id="theme">\(themeCSS)</style>
        <script src="lede-asset://js/highlight.min.js"></script>
        </head>
        <body>
        <article id="content"></article>
        <script nonce="\(nonce)">\(script)</script>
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
            reading: lineForY(window.scrollY + Math.min(view * 0.3, Math.max(0, window.scrollY))),
            atEnd: window.scrollY + view >= document.documentElement.scrollHeight - 4,
          });
        });
      }, { passive: true });

      // Find in preview: every match is a Range over one text node; all are tinted with a CSS
      // highlight and the current one is the selection.
      let found = { needle: '', generation: -1, ranges: [], index: -1 };

      function findRanges(needle) {
        const ranges = [];
        const walker = document.createTreeWalker(content, NodeFilter.SHOW_TEXT, {
          acceptNode(node) {
            const parent = node.parentElement;
            // KaTeX keeps an invisible MathML copy of each formula; diagrams are SVG text.
            if (!parent || parent.closest('.katex-mathml, svg')) return NodeFilter.FILTER_REJECT;
            return NodeFilter.FILTER_ACCEPT;
          },
        });
        for (let node = walker.nextNode(); node; node = walker.nextNode()) {
          const text = node.data.toLowerCase();
          for (let i = text.indexOf(needle); i !== -1; i = text.indexOf(needle, i + needle.length)) {
            const range = document.createRange();
            range.setStart(node, i);
            range.setEnd(node, i + needle.length);
            ranges.push(range);
          }
        }
        return ranges;
      }

      function clearFind() {
        found = { needle: '', generation: -1, ranges: [], index: -1 };
        window.CSS?.highlights?.delete('lede-find');
        window.getSelection().removeAllRanges();
      }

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

      // Diagram viewer: expand a diagram to fill the window, then zoom (pinch, ⌘-scroll, + and −)
      // and pan (scroll or drag). Esc or the close button returns to the page.
      const expandIcon = '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M9.5 2.5h4v4M6.5 13.5h-4v-4M13.5 2.5L9 7M2.5 13.5L7 9" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></svg>';

      function addExpandButton(figure) {
        const button = document.createElement('button');
        button.className = 'diagram-expand';
        button.type = 'button';
        button.title = 'Expand diagram';
        button.innerHTML = expandIcon;
        button.addEventListener('click', (event) => { event.stopPropagation(); openViewer(figure); });
        figure.appendChild(button);
        figure.addEventListener('dblclick', () => openViewer(figure));
      }

      let viewer = null;

      function openViewer(figure) {
        const source = figure.querySelector('svg');
        if (!source || viewer) return;
        const box = source.viewBox.baseVal;
        const natural = { w: box && box.width ? box.width : source.getBoundingClientRect().width,
                          h: box && box.height ? box.height : source.getBoundingClientRect().height };
        const svg = source.cloneNode(true);
        svg.removeAttribute('style');
        svg.setAttribute('width', natural.w);
        svg.setAttribute('height', natural.h);

        const root = document.createElement('div');
        root.className = 'diagram-viewer';
        root.tabIndex = -1;
        const stage = document.createElement('div');
        stage.className = 'dv-stage';
        stage.appendChild(svg);
        const bar = document.createElement('div');
        bar.className = 'dv-bar';
        bar.innerHTML = '<button type="button" data-act="out" title="Zoom out (−)">−</button>'
          + '<span class="dv-level"></span>'
          + '<button type="button" data-act="in" title="Zoom in (+)">+</button>'
          + '<span class="dv-sep"></span>'
          + '<button type="button" data-act="fit" title="Fit to window (0)">Fit</button>'
          + '<button type="button" data-act="actual" title="Actual size (1)">1:1</button>'
          + '<span class="dv-sep"></span>'
          + '<button type="button" data-act="close" title="Close (Esc)">✕</button>';
        root.append(stage, bar);
        document.body.appendChild(root);
        document.body.classList.add('viewing-diagram');

        const view = { scale: 1, x: 0, y: 0 };
        const level = bar.querySelector('.dv-level');
        const apply = () => {
          stage.style.transform = `translate(${view.x}px, ${view.y}px) scale(${view.scale})`;
          level.textContent = Math.round(view.scale * 100) + '%';
        };
        const zoomTo = (scale, cx = innerWidth / 2, cy = innerHeight / 2) => {
          scale = Math.min(12, Math.max(0.1, scale));
          view.x = cx - (cx - view.x) * (scale / view.scale);
          view.y = cy - (cy - view.y) * (scale / view.scale);
          view.scale = scale;
          apply();
        };
        const center = (scale) => {
          view.scale = scale;
          view.x = (innerWidth - natural.w * scale) / 2;
          view.y = (innerHeight - 56 - natural.h * scale) / 2;
          apply();
        };
        const fit = () => center(Math.min(4, (innerWidth - 96) / natural.w, (innerHeight - 140) / natural.h));
        fit();

        root.addEventListener('wheel', (event) => {
          event.preventDefault();
          if (event.ctrlKey || event.metaKey) {
            zoomTo(view.scale * Math.exp(-event.deltaY * 0.01), event.clientX, event.clientY);
          } else {
            view.x -= event.deltaX;
            view.y -= event.deltaY;
            apply();
          }
        }, { passive: false });
        let gestureStart = 1;
        root.addEventListener('gesturestart', (event) => { event.preventDefault(); gestureStart = view.scale; });
        root.addEventListener('gesturechange', (event) => {
          event.preventDefault();
          zoomTo(gestureStart * event.scale, event.clientX, event.clientY);
        });
        let drag = null;
        stage.addEventListener('pointerdown', (event) => {
          drag = { x: event.clientX - view.x, y: event.clientY - view.y };
          stage.setPointerCapture(event.pointerId);
          stage.classList.add('dragging');
        });
        stage.addEventListener('pointermove', (event) => {
          if (!drag) return;
          view.x = event.clientX - drag.x;
          view.y = event.clientY - drag.y;
          apply();
        });
        const endDrag = () => { drag = null; stage.classList.remove('dragging'); };
        stage.addEventListener('pointerup', endDrag);
        stage.addEventListener('pointercancel', endDrag);
        stage.addEventListener('dblclick', (event) => zoomTo(view.scale * 2, event.clientX, event.clientY));

        const actions = {
          in: () => zoomTo(view.scale * 1.25),
          out: () => zoomTo(view.scale / 1.25),
          fit,
          actual: () => center(1),
          close: closeViewer,
        };
        bar.addEventListener('click', (event) => actions[event.target.closest('button')?.dataset.act]?.());
        const onKey = (event) => {
          const key = { Escape: 'close', '+': 'in', '=': 'in', '-': 'out', '0': 'fit', '1': 'actual' }[event.key];
          if (!key) return;
          event.preventDefault();
          event.stopPropagation();
          actions[key]();
        };
        const onResize = () => fit();
        document.addEventListener('keydown', onKey, true);
        window.addEventListener('resize', onResize);
        viewer = { root, cleanup: () => {
          document.removeEventListener('keydown', onKey, true);
          window.removeEventListener('resize', onResize);
        } };
        requestAnimationFrame(() => root.classList.add('open'));
        root.focus();
      }

      function closeViewer() {
        if (!viewer) return;
        viewer.cleanup();
        viewer.root.remove();
        viewer = null;
        document.body.classList.remove('viewing-diagram');
      }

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
            addExpandButton(figure);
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
          closeViewer();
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
          root.querySelectorAll('script, meta[http-equiv], .diagram-expand, .diagram-viewer').forEach((el) => el.remove());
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
        /// Selects and scrolls to the next (or previous) match. Matches any part of a word, ignoring case.
        /// Returns [match count, current match (1-based)].
        find(query, backwards) {
          const selection = window.getSelection();
          const needle = (query || '').toLowerCase();
          if (!needle) { clearFind(); return [0, 0]; }
          if (needle !== found.needle || found.generation !== generation) {
            const previous = found.ranges[found.index];
            found = { needle, generation, ranges: findRanges(needle), index: -1 };
            window.CSS?.highlights?.set('lede-find', new Highlight(...found.ranges));
            // Typing on keeps the search where it was (or, for a new search, starts from what's on
            // screen) rather than jumping back to the top of the document.
            const ranges = found.ranges;
            let start = -1;
            let anchored = false;
            try {
              if (previous) {
                start = ranges.findIndex((r) => r.compareBoundaryPoints(Range.START_TO_START, previous) >= 0);
                anchored = true;
              }
            } catch (e) { /* The previous match was in content that has since been replaced. */ }
            if (!anchored) start = ranges.findIndex((r) => r.getBoundingClientRect().bottom >= 0);
            if (start === -1) start = 0;
            found.index = backwards ? (start - 1 + ranges.length) % Math.max(1, ranges.length) : start;
          } else if (found.ranges.length) {
            found.index = (found.index + (backwards ? -1 : 1) + found.ranges.length) % found.ranges.length;
          }
          const ranges = found.ranges;
          // No match: drop the previous match's highlight so it doesn't look found.
          if (!ranges.length) { window.getSelection().removeAllRanges(); return [0, 0]; }
          const range = ranges[found.index];
          selection.removeAllRanges();
          selection.addRange(range);
          const rect = range.getBoundingClientRect();
          if (rect.top < 60 || rect.bottom > window.innerHeight - 40) {
            window.scrollTo({ top: window.scrollY + rect.top - window.innerHeight / 2, behavior: 'smooth' });
          }
          return [ranges.length, found.index + 1];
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
