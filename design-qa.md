# AutoMod AI Profiles Notes and Navigation Design QA

## Sources

- Main reference: `/var/folders/d_/rtb2vrp10vx0t0pylkb8hzcc0000gn/T/codex-clipboard-a6f8a9e5-34d3-4daf-a2a0-827fe726f411.png`
- Notes defect reference: `/var/folders/d_/rtb2vrp10vx0t0pylkb8hzcc0000gn/T/codex-clipboard-d066bd04-ad53-463b-bce6-1b8d35fa009d.png`
- Notes trim reference: `/var/folders/d_/rtb2vrp10vx0t0pylkb8hzcc0000gn/T/codex-clipboard-36070ca3-612c-4f50-b35b-e2768a27aebf.png`
- Three-profile defect reference: `/var/folders/d_/rtb2vrp10vx0t0pylkb8hzcc0000gn/T/codex-clipboard-6bf16f2a-003e-47a7-ae82-71adf24a14a0.png`
- Profiles result: `/Users/ericwooley/.codex/visualizations/2026/08/25/automod-tabs-notes/profiles.jpeg`
- Add Profile result: `/Users/ericwooley/.codex/visualizations/2026/08/25/automod-tabs-notes/addProfile.jpeg`
- Instructions result: `/Users/ericwooley/.codex/visualizations/2026/08/25/automod-tabs-notes/instructions.jpeg`
- Structured Notes result: `/Users/ericwooley/.codex/visualizations/2026/08/25/automod-tabs-notes/notesQuickClean.jpeg`
- Free-form Notes result: `/Users/ericwooley/.codex/visualizations/2026/08/25/automod-tabs-notes/notesFinal.jpeg`
- Dense profile result: `/Users/ericwooley/.codex/visualizations/2026/08/25/automod-tabs-notes/profilesDenseThree.jpeg`
- Live viewport: 1835 by 768 pixels at 1x capture density.
- Main state: The leveling profile is selected and active.
- Notes state: The free-form tab is active in the compact unlocked window.

## Full-view comparison

- The main window uses the same centered title bar, inset borders, dark texture, gold headings, and red action buttons.
- The main window keeps the compact 1000 by 600 game-unit size.
- Native tabs replace the large button navigation and connect directly to the frame.
- The Notes window leaves the game, action bars, chat, quest tracker, and combat meter visible.
- The Notes window keeps the title, controls, content, inset, and tabs inside one frame.

## Focused comparison

- The Notes title stays inside the title bar and no longer overlaps the content.
- The inset border encloses structured rows and free-form text.
- The bottom tabs stay visible inside the footer at the minimum window size.
- The frame and list move together during a drag.
- The resize grip changes the complete window without detaching the content.
- The main tabs use native selected and unselected states.
- The three main views keep one consistent texture and trim system.
- Three dense profile rows remain inside the list panel without touching the details panel.

## Fidelity surfaces

- Fonts: Native World of Warcraft fonts remain readable at the live game scale.
- Typography: Gold headings and white body text preserve the existing hierarchy.
- Spacing: Compact insets and row heights maximize information density without overlap.
- Colors: Native dark panels, gold trim, red controls, and green active states remain consistent.
- Images: Profile and spell icons use native World of Warcraft textures.
- Copy: Each main view explains its task for a user who does not know AutoMod AI Profiles.

## Interaction checks

- Profiles, Add Profile, and Instructions switch through native tabs.
- Quick and Notes switch through native bottom tabs.
- Lock prevents movement and Unlock restores movement.
- Drag moves the full Notes frame and its content.
- Resize keeps the inset, content, tabs, and controls connected.
- Instructions accepts multiline content without a Classic Era API error.
- Selecting the third profile updates the details panel without overlap.
- AutoMod AI Profiles produced no script error after the final reload.
- Peddler produced an unrelated error during clicks while script errors were visible.

## Comparison history

1. The first Notes build let the frame move independently from its content.
2. The second build placed tabs behind the frame edge.
3. The third build used an incompatible inset reference in Classic Era.
4. The final build creates its own native inset and places tabs inside the footer.
5. The main window now uses native tabs instead of button-shaped tab copies.
6. The Instructions tab now measures text with a FontString supported by Classic Era.
7. The profile list now uses dense rows and a native scroll area for additional profiles.

## Findings

- P0 findings: 0
- P1 findings: 0
- P2 findings: 0
- P3 findings: 0

final result: passed
