# The Subul app icon, as code. Run `python3 mark.py` here to rewrite the SVGs, then render the PNGs with
# rsvg-convert (librsvg) at the sizes the platforms use:
#   icon.svg        iOS AppIcon set (no transparency), Play Store 512 (store/icon-512.png)
#   round.svg       Android legacy ic_launcher (48dp), web icons and favicon
#   foreground.svg  Android adaptive/monochrome foreground (108dp), Android 12+ splash icon
#   maskable.svg    web maskable icons
#   splash.svg      launch image on the paper background (128dp; iOS LaunchImage)
#   feature.svg     Play Store feature graphic 1024x500 (needs the Amiri and IBM Plex Sans Arabic fonts installed)
# The Subul mark: a pointed arch (a "bab", door) with a path running through it toward a star.
def mark(stroke, star, scale=1.0, cx=512, cy=512):
    def t(x, y): return (cx + (x - 512) * scale, cy + (y - 540) * scale)
    def P(*pts): return ' '.join(f'{x:.1f} {y:.1f}' for x, y in (t(*p) for p in pts))
    sw = 46 * scale
    arch = (f'<path d="M{P((322, 830))} L{P((322, 470))} '
            f'C{P((322, 340), (420, 270), (512, 210))} C{P((604, 270), (702, 340), (702, 470))} L{P((702, 830))}"/>')
    road = (f'<g stroke-width="{34 * scale:.1f}"><path d="M{P((404, 830))} L{P((480, 585))}"/>'
            f'<path d="M{P((620, 830))} L{P((544, 585))}"/></g>')
    sc = t(512, 440); r = 52 * scale
    stars = ''.join(f'<rect x="{sc[0]-r:.1f}" y="{sc[1]-r:.1f}" width="{2*r:.1f}" height="{2*r:.1f}" fill="{star}"'
                    f' transform="rotate({a} {sc[0]:.1f} {sc[1]:.1f})"/>' for a in (0, 45))
    return (f'<g fill="none" stroke="{stroke}" stroke-width="{sw:.1f}" stroke-linecap="round" stroke-linejoin="round">'
            + arch + road + '</g>' + stars)

GREEN, CREAM, GOLD = '#2E6B5E', '#F7F4EC', '#E2C98F'
def svg(body, bg=None, size=1024, radius=0):
    rect = f'<rect width="1024" height="1024" rx="{radius}" fill="{bg}"/>' if bg else ''
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 1024 1024">{rect}{body}</svg>'

open('icon.svg', 'w').write(svg(mark(CREAM, GOLD), bg=GREEN))                    # full square: iOS, legacy Android
open('round.svg', 'w').write(svg(mark(CREAM, GOLD), bg=GREEN, radius=230))       # preview, web
open('foreground.svg', 'w').write(svg(mark(CREAM, GOLD, scale=0.62)))           # Android adaptive: 66% safe zone
open('maskable.svg', 'w').write(svg(mark(CREAM, GOLD, scale=0.74), bg=GREEN))    # web maskable: 80% safe zone
open('splash.svg', 'w').write(svg(mark(GREEN, '#C29A45', scale=0.9)))            # launch screen: on cream
