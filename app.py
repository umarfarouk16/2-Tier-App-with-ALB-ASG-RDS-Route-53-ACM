import os
from flask import Flask, render_template, request, redirect, url_for, flash
from flask_sqlalchemy import SQLAlchemy
from jinja2 import DictLoader

# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------

_DB_HOST = os.environ.get("DB_HOST", "")

if _DB_HOST:
    _DB_USER     = os.environ.get("DB_USER", "postgres")
    _DB_PASSWORD = os.environ.get("DB_PASSWORD", "")
    _DB_PORT     = os.environ.get("DB_PORT", "5432")
    _DB_NAME     = os.environ.get("DB_NAME", "appdb")
    _DB_SSL_MODE = os.environ.get("DB_SSL_MODE", "require")
    _DB_URI = (
        f"postgresql+psycopg2://{_DB_USER}:{_DB_PASSWORD}"
        f"@{_DB_HOST}:{_DB_PORT}/{_DB_NAME}"
        f"?sslmode={_DB_SSL_MODE}"
    )
else:
    _DB_URI = "sqlite:///app.db"

app = Flask(__name__)
app.config["SECRET_KEY"] = os.environ.get("SECRET_KEY", "change-me-in-production")
app.config["SQLALCHEMY_DATABASE_URI"] = _DB_URI
app.config["SQLALCHEMY_TRACK_MODIFICATIONS"] = False

db = SQLAlchemy(app)


# ---------------------------------------------------------------------------
# Templates (inlined)
# ---------------------------------------------------------------------------

BASE_HTML = """<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>{% block title %}Inventory App{% endblock %}</title>
  <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet" />
</head>
<body>
  <nav class="navbar navbar-expand-lg navbar-dark bg-primary mb-4">
    <div class="container">
      <a class="navbar-brand fw-bold" href="{{ url_for('index') }}">Inventory App</a>
      <a class="btn btn-outline-light btn-sm" href="{{ url_for('add_item') }}">+ Add Item</a>
    </div>
  </nav>

  <div class="container">
    {% with messages = get_flashed_messages(with_categories=true) %}
      {% for category, message in messages %}
        <div class="alert alert-{{ category }} alert-dismissible fade show" role="alert">
          {{ message }}
          <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
        </div>
      {% endfor %}
    {% endwith %}

    {% block content %}{% endblock %}
  </div>

  <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>
"""

INDEX_HTML = """{% extends "base.html" %}
{% block title %}Items{% endblock %}
{% block content %}
<div class="d-flex justify-content-between align-items-center mb-3">
  <h2>Items <span class="badge bg-secondary">{{ items|length }}</span></h2>
  <a href="{{ url_for('add_item') }}" class="btn btn-primary">+ Add Item</a>
</div>

{% if items %}
<table class="table table-bordered table-hover align-middle">
  <thead class="table-dark">
    <tr>
      <th>#</th><th>Name</th><th>Description</th><th>Quantity</th><th>Actions</th>
    </tr>
  </thead>
  <tbody>
    {% for item in items %}
    <tr>
      <td>{{ item.id }}</td>
      <td>{{ item.name }}</td>
      <td>{{ item.description or "—" }}</td>
      <td>{{ item.quantity }}</td>
      <td>
        <a href="{{ url_for('edit_item', item_id=item.id) }}" class="btn btn-sm btn-warning me-1">Edit</a>
        <form method="POST" action="{{ url_for('delete_item', item_id=item.id) }}"
              class="d-inline" onsubmit="return confirm('Delete this item?')">
          <button type="submit" class="btn btn-sm btn-danger">Delete</button>
        </form>
      </td>
    </tr>
    {% endfor %}
  </tbody>
</table>
{% else %}
<div class="alert alert-info">No items yet. <a href="{{ url_for('add_item') }}">Add one!</a></div>
{% endif %}
{% endblock %}
"""

FORM_HTML = """{% extends "base.html" %}
{% block title %}{{ action }} Item{% endblock %}
{% block content %}
<div class="row justify-content-center">
  <div class="col-md-6">
    <h2 class="mb-4">{{ action }} Item</h2>
    <form method="POST">
      <div class="mb-3">
        <label for="name" class="form-label">Name <span class="text-danger">*</span></label>
        <input type="text" id="name" name="name" class="form-control"
               value="{{ item.name if item else '' }}" required />
      </div>
      <div class="mb-3">
        <label for="description" class="form-label">Description</label>
        <input type="text" id="description" name="description" class="form-control"
               value="{{ item.description if item else '' }}" />
      </div>
      <div class="mb-3">
        <label for="quantity" class="form-label">Quantity</label>
        <input type="number" id="quantity" name="quantity" class="form-control"
               min="0" value="{{ item.quantity if item else 0 }}" />
      </div>
      <div class="d-flex gap-2">
        <button type="submit" class="btn btn-primary">{{ action }}</button>
        <a href="{{ url_for('index') }}" class="btn btn-secondary">Cancel</a>
      </div>
    </form>
  </div>
</div>
{% endblock %}
"""

app.jinja_loader = DictLoader({
    "base.html":  BASE_HTML,
    "index.html": INDEX_HTML,
    "form.html":  FORM_HTML,
})


# ---------------------------------------------------------------------------
# Model
# ---------------------------------------------------------------------------

class Item(db.Model):
    __tablename__ = "items"

    id          = db.Column(db.Integer, primary_key=True)
    name        = db.Column(db.String(100), nullable=False)
    description = db.Column(db.String(255))
    quantity    = db.Column(db.Integer, default=0)

    def __repr__(self):
        return f"<Item {self.id}: {self.name}>"


# ---------------------------------------------------------------------------
# Routes
# ---------------------------------------------------------------------------

@app.route("/")
def index():
    items = Item.query.order_by(Item.id.desc()).all()
    return render_template("index.html", items=items)


@app.route("/add", methods=["GET", "POST"])
def add_item():
    if request.method == "POST":
        name     = request.form.get("name", "").strip()
        desc     = request.form.get("description", "").strip()
        quantity = request.form.get("quantity", 0)

        if not name:
            flash("Name is required.", "danger")
            return render_template("form.html", action="Add", item=None)

        db.session.add(Item(name=name, description=desc, quantity=int(quantity)))
        db.session.commit()
        flash(f'Item "{name}" added successfully.', "success")
        return redirect(url_for("index"))

    return render_template("form.html", action="Add", item=None)


@app.route("/edit/<int:item_id>", methods=["GET", "POST"])
def edit_item(item_id):
    item = Item.query.get_or_404(item_id)

    if request.method == "POST":
        item.name        = request.form.get("name", "").strip()
        item.description = request.form.get("description", "").strip()
        item.quantity    = int(request.form.get("quantity", 0))

        if not item.name:
            flash("Name is required.", "danger")
            return render_template("form.html", action="Edit", item=item)

        db.session.commit()
        flash(f'Item "{item.name}" updated.', "success")
        return redirect(url_for("index"))

    return render_template("form.html", action="Edit", item=item)


@app.route("/delete/<int:item_id>", methods=["POST"])
def delete_item(item_id):
    item = Item.query.get_or_404(item_id)
    db.session.delete(item)
    db.session.commit()
    flash(f'Item "{item.name}" deleted.', "info")
    return redirect(url_for("index"))


@app.route("/health")
def health():
    """Health-check endpoint for ALB target group."""
    try:
        db.session.execute(db.text("SELECT 1"))
        return {"status": "healthy", "database": "connected"}, 200
    except Exception as exc:
        return {"status": "unhealthy", "error": str(exc)}, 500


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

if __name__ == "__main__":
    with app.app_context():
        db.create_all()
    app.run(host="0.0.0.0", port=5000, debug=False)
