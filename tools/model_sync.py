"""Explicit local review generation."""
if __package__:
    from .model_publish import publish
    from .model_records import local
    from .model_storage import paths
else:
    from model_publish import publish
    from model_records import local
    from model_storage import paths


def sync(root, model, part, blender='blender'):
    _, store = paths(root, model, part)
    draft = local(store, 'draft.blend')
    return publish(root, model, part, 'auto', draft.relative_to(root).as_posix(),
                   None, None, blender, automatic=True)
