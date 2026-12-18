"""Render static hero cards and their stock icon sprite sheet for the design page."""

import base64
from html import escape
import re


BEGIN = "<!-- BEGIN GENERATED HERO CARDS -->\n"
END = "<!-- END GENERATED HERO CARDS -->\n"
ICON_SOURCE = re.compile(r'^    (\w+) = \{\n(.*?)^    \},$', re.M | re.S)
ICON_ENTRY = re.compile(r'^ +([a-z_]+) = "([\w/-]+\.png)",$', re.M)
EMBEDDED_ICON = re.compile(r'data-stock-path="([\w/-]+\.png)" href="data:image/png;base64,([A-Za-z0-9+/=]+)"')


def render(page, data, icon_source, branch_id, stock_images):
    overrides = {name: dict(ICON_ENTRY.findall(block)) for name, block in ICON_SOURCE.findall(icon_source)}
    defaults = dict(ICON_ENTRY.findall(ICON_SOURCE.sub('', icon_source)))
    head, rest = page.split(BEGIN, 1)
    old, tail = rest.split(END, 1)
    embedded = dict(EMBEDDED_ICON.findall(old))
    used = {}

    def grid(branches, role, hero_id=''):
        lines = ['      <div class="cards">']
        for branch in branches:
            key = branch_id(branch)
            path = overrides.get(hero_id, {}).get(key, defaults[key])
            symbol = used.setdefault(path, 'stock-' + path.removesuffix('.png').replace('/', '-'))
            title = escape(branch['title'])
            level = 4 if not hero_id else 5
            capstone = branch.get('capstone')
            lines += [f'        <article class="card {role} upgrade">',
                      f'          <div class="item-head"><svg class="stock-icon" aria-hidden="true"><use href="#{symbol}"/></svg><h{level}>{title}</h{level}></div>',
                      f'          <p>{escape(branch["effect"])}</p>', '          <ol>']
            lines.extend(f'            <li>{escape(text)}</li>' for text in branch['ranks'])
            if capstone:
                lines.append(f'            <li><strong>Capstone (requires current hero rank 10+):</strong> {escape(capstone)}</li>')
            lines += ['          </ol>', '        </article>']
        return lines + ['      </div>']

    heroes = data['heroes']
    lines = ['    <nav aria-label="Jump to a hero">', '      <a href="#shared">Shared branches</a>']
    lines += [f'      <a href="#{hero["name"].lower()}">{escape(hero["name"])}</a>' for hero in heroes]
    lines += ['    </nav>', '    <section id="shared" class="hero-group">', '      <h3>Shared branches</h3>',
              '      <p>These 20 choices are available to each hero. Effects within a branch are totals, not added together.</p>',
              *grid(data['shared'], 'support'), '    </section>', '    <section id="hero-roster">', '      <h3>Hero roster</h3>']
    for hero in heroes:
        name, role = hero['name'], hero['role']
        style = {'Tank': 'tank', 'ADC': 'attack', 'Support': 'support'}[role]
        label = 'Attack (ADC)' if role == 'ADC' else role
        lines += [f'    <section id="{name.lower()}" class="hero-group {style}">',
                  f'      <h4>{escape(name)} <span class="tag role">{label}</span></h4>',
                  f'      <p><strong>Inherited at rank 0:</strong> {escape(hero["inherited"])}</p>',
                  '      <p><a href="#shared">Shared branches</a> / <a href="#comparison">Resistance comparison</a></p>',
                  *grid(hero['branches'], style, f'CP_Hero_{name}'), '    </section>']
    lines.append('    </section>')

    sheet = ['    <svg class="stock-sheet" width="0" height="0" aria-hidden="true">']
    for path, symbol in sorted(used.items()):
        if stock_images is not None:
            png = (stock_images / path).read_bytes()
            if not png.startswith(b'\x89PNG\r\n\x1a\n'):
                raise ValueError(f'Not a PNG: {path}')
            encoded = base64.b64encode(png).decode('ascii')
        elif path in embedded:
            encoded = embedded[path]
        else:
            raise ValueError(f'Missing stock icon {path}; supply --core-images')
        sheet.append(f'      <symbol id="{symbol}" viewBox="0 0 72 72">\n'
                     f'        <image width="72" height="72" data-stock-path="{path}" href="data:image/png;base64,{encoded}"/>\n'
                     '      </symbol>')
    sheet.append('    </svg>')
    return head + BEGIN + '\n'.join(sheet + lines) + '\n' + END + tail
