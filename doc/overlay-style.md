# Helmet overlay style

Use `OverlayPanel` for boxed content in the helmet HUD. The on-foot Role Panel
in Frontier Developments' *Elite Dangerous* is the visual reference.

- **Surface.** Use near-black glass with a subtle cyan tint at the edges.
  The shared background opacity (30 to 100%, 75% by default) applies to the glass
  surfaces of docking diagrams as well.
- **Frame.** Use a thin, straight cyan rim. Draw short, brighter marks at all
  four corners.
- **Heading.** Use off-white Aldrich in uppercase, aligned left and separated
  from the content by a fine cyan rule. A map-only panel can fill the glass.
- **Content.** Use Sintony for readable text, with off-white for values and
  muted blue-grey for secondary labels. Use cyan for helmet symbology and
  reserve amber for content that needs emphasis. Panel headings use 22.5 px
  and panel body text uses 17.5 px.
- **Placement.** Leave a 2 px gap between anchored panels and the viewport edge.
  Let `GuiFocus` control when panels appear and keep content readable against
  changing scenery.
- **Visor curvature.** The Impeller filter projects the panels and their
  contents together onto an outward curve. The horizontal and vertical
  strengths default to 25% each. Debug corners retain the viewport coordinates.
