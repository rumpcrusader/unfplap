# Component

A component is a top-level directory that owns one concept. It is not a service and it is not a
node tree: it has no facade and no node contract. The shape inside the directory is free; no file
name is fixed by the framework. The first component is `body`; `docs/body.md` owns its concept and
its public files are the stable body handles.

## The public surface

The reviewed public surface is `architecture/components.json`. Each entry names the component, its
composition scope and the files other owners may preload. Every other file in the directory is
private to the component.

The registry is the contract, not a facade. A component may be one class, a few classes or a
module with no scene object at all. Its public files are the API; their public members are the
reviewed code surface.

A component root carries no `api.gd`: that name belongs to a service. The registry refuses a
component root that would otherwise be discovered as a service.

## Boundaries

A component may read service facades, public node contracts, shared data, other components' public
files and its own files. It never reads a service-private file, a node-private file or an
act-private file, and it never reads another component's private file.

Outside owners may preload only the component's public files. A public file is a stable dependency;
a private file is an implementation detail and may move freely.

A component declares its scope in the registry. The cross-scope rule treats a public component
file like any other public contract, so a consumer in the other scope reaches it through the
public surface, not through an internal file.

## Documentation and review

A component ships `docs/<id>.md`, named after its directory. The doc owns the concept, its policy
and the outcomes; it does not inventory its files or members.

Adding, removing or renaming a public file is a public-surface change. It is proposed with its
justification and the list of consumers, and the registry changes in the same commit as the code.
