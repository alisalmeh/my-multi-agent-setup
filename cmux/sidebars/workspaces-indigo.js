// Left sidebar matched to the reference mockup: Workspaces, Sessions, Integrations, Settings.
// Everything is live: rows are real workspaces, "n sessions" is the number of open tabs.

const C = {
  text: "#E3E4EF", sub: "#8B8DA3", icon: "#B9BBCD", accent: "#C79BEA", folder: "#7C9CF5",
  card: "#433E53", hover: "#2A2A3B", badge: "#3A394D",
  on: "#86E08A", attention: "#F5A97F", off: "#5A5C70",
};

const workspaces = () => data.workspaces() ?? [];
const count = (w) => w.tabCount ?? (w.tabs ?? []).length;
const plural = (n) => n + (n === 1 ? " session" : " sessions");
const waiting = (w) => (w.unread ?? 0) > 0 || (w.agents ?? []).some((a) => a.status === "needs_input");
const working = (w) => (w.agents ?? []).some((a) => a.status === "working");
const dot = (w) => (!w.selected && waiting(w) ? C.attention : w.selected || working(w) ? C.on : C.off);

const [showSessions, setShowSessions] = signal(false);
const sessions = computed(() =>
  !showSessions() ? [] : workspaces().flatMap((w) =>
    (w.tabs ?? []).filter((t) => t.surfaceId).map((t) => ({ id: t.surfaceId, title: t.title, ws: w.id }))
  ).slice(0, 30));

const [renaming, setRenaming] = signal(null);
const rows = computed(() => workspaces().map((w) => ({ w, id: w.id, key: w.id + (renaming() === w.id ? ":edit" : "") })));

function workspaceRow(r) {
  const w = () => r().w;
  const title = renaming() === r().id
    ? TextField(() => w().title, {
        onSubmit: (t) => { if (t.trim()) cmux("workspace.rename", { workspace_id: r().id, title: t.trim() }); setRenaming(null); },
        onCancel: () => setRenaming(null),
      }).font(14)
    : Text(() => w().title).font(14).weight("medium").color(C.text).lineLimit(1).layoutPriority(2);
  return HStack({ spacing: 11 }, [
    Image(() => (w().selected ? "folder.fill" : "folder")).font(16).color(() => (w().selected ? C.folder : C.icon)).frame({ width: 22 }),
    VStack({ spacing: 2, alignment: "leading" }, [
      title,
      Text(() => plural(count(w()))).font(12).color(C.sub).lineLimit(1),
    ]).layoutPriority(2),
    Spacer(),
    Circle({ size: 8 }).fill(() => dot(w())),
  ])
    .paddingHorizontal(11)
    .paddingVertical(8)
    .background(() => (w().selected ? C.card : "clear"))
    .hoverBackground(C.hover)
    .cornerRadius(9)
    .onTap(() => cmux("workspace.select", { workspace_id: r().id }))
    .contextMenu([
      Button("Rename", () => setRenaming(r().id)),
      Divider(),
      Button("Close Workspace", () => cmux("workspace.close", { workspace_id: r().id })).destructive(),
    ]);
}

function navRow(symbol, label, onTap, badge) {
  return HStack({ spacing: 12 }, [
    Image(symbol).font(15).color(C.icon).frame({ width: 22 }),
    Text(label).font(14).color(C.text).lineLimit(1).layoutPriority(2),
    Spacer(),
    ...(badge ? [Text(badge).font(12).weight("medium").color(C.text).paddingHorizontal(9).paddingVertical(3).background(C.badge).cornerRadius(9)] : []),
  ])
    .paddingHorizontal(10)
    .paddingVertical(9)
    .hoverBackground(C.hover)
    .cornerRadius(9)
    .onTap(onTap);
}

sidebar(() =>
  VStack({ spacing: 4, alignment: "leading" }, [
    HStack({ spacing: 11 }, [
      Image("square.stack.3d.up").font(15).color(C.accent).frame({ width: 22 }),
      Text("Workspaces").font(14).weight("medium").color(C.text).lineLimit(1).layoutPriority(2),
      Spacer(),
      Image("plus").font(14).color(C.icon).padding(4).hoverBackground(C.hover).cornerRadius(6)
        .onTap(() => cmux("workspace.create", { focus: true })),
    ]).paddingHorizontal(10).paddingVertical(8),

    Reorderable(
      {
        items: () => rows(),
        key: (r) => r.key,
        spacing: 5,
        onMove: (key, index) => cmux("workspace.reorder", { workspace_id: key.replace(":edit", ""), index }),
      },
      workspaceRow
    ),

    Divider().paddingHorizontal(8).paddingVertical(12),

    navRow("square.3.layers.3d", "Sessions", () => setShowSessions(!showSessions()),
      () => String(workspaces().reduce((n, w) => n + count(w), 0))),
    ForEach({ items: () => sessions(), key: (s) => s.id }, (s) =>
      Text(() => s().title).font(12).color(C.sub).lineLimit(1)
        .paddingVertical(4).paddingHorizontal(10)
        .frame({ maxWidth: Infinity, alignment: "leading" })
        .hoverBackground(C.hover).cornerRadius(6)
        .onTap(() => cmux("surface.focus", { surface_id: s().id, workspace_id: s().ws }))),
    navRow("gearshape", "Integrations", () => cmux("settings.open", { target: "automation" })),
    navRow("slider.horizontal.3", "Settings", () => cmux("settings.open", {})),
    Spacer(),
  ]).padding(8)
);
