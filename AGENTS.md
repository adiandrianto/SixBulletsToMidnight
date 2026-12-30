## Godot Development Workflow

- Prefer direct filesystem access for GDScript,
  resources, shaders, and code refactoring.
- Use Godot MCP when editor interaction provides
  a meaningful advantage.
- Use MCP for editor state inspection, visual
  verification, and runtime debugging when available.
- Check for unsaved editor changes before modifying
  open scenes externally.
- Prefer direct file edits for bulk changes.
- Validate changes using Godot CLI or MCP.
- Do not require MCP when direct access is sufficient.