import Foundation

enum PreviewTemplate {
    static func page(themeCSS: String) -> String {
        """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline' lede-asset:; img-src lede-asset: data:; font-src lede-asset: data:">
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

    /// Page logic: content/theme updates, code highlighting, and lazily loaded Mermaid.
    static let script = """
    (() => {
      const content = document.getElementById('content');
      const darkQuery = matchMedia('(prefers-color-scheme: dark)');
      let mermaidLoad = null;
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
        root.querySelectorAll('pre code[class*="language-"]:not(.language-mermaid)').forEach((el) => {
          try { hljs.highlightElement(el); } catch (e) { console.error(e); }
        });
      }

      function resolveImages(root) {
        root.querySelectorAll('img').forEach((img) => {
          const src = img.getAttribute('src');
          if (!src || /^[a-z][a-z0-9+.-]*:/i.test(src) || src.startsWith('/') || src.startsWith('#')) return;
          img.src = 'lede-asset://doc/' + src.replace(/^\\.\\//, '');
        });
      }

      function markTasks(root) {
        root.querySelectorAll('li > input[type="checkbox"]').forEach((box) => box.parentElement.classList.add('task'));
      }

      function collectDiagrams(root) {
        root.querySelectorAll('pre > code.language-mermaid').forEach((code) => {
          const figure = document.createElement('figure');
          figure.className = 'diagram';
          figure.dataset.source = code.textContent;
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
          flowchart: { htmlLabels: false },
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
          resolveImages(content);
          highlightCode(content);
          collectDiagrams(content);
          renderDiagrams();
        },
        setTheme(css) {
          document.getElementById('theme').textContent = css;
          generation += 1;
          renderDiagrams();
        },
        setFullWidth(on) { document.body.classList.toggle('full-width', on); },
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
