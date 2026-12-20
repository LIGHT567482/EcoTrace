import { useEffect, useState } from "react";
import { api } from "../../api";

const GROUP_BY_OPTIONS = [
  ["TYPE", "Type"],
  ["BRAND", "Brand"],
  ["SIZE", "Size"],
  ["MODEL", "Model"],
  ["MATERIAL", "Material"],
  ["OTHER", "Other"],
];

function errorText(err) {
  return err.data && typeof err.data === "object"
    ? Object.values(err.data).flat().join(" ")
    : err.message;
}

export default function CategoriesPage() {
  const [categories, setCategories] = useState([]);
  const [error, setError] = useState("");
  const [search, setSearch] = useState("");
  const [categoryName, setCategoryName] = useState("");
  const [groupBy, setGroupBy] = useState("");
  const [groupByOther, setGroupByOther] = useState("");
  const [categoryBusy, setCategoryBusy] = useState(false);
  const [form, setForm] = useState({
    category: "",
    name: "",
    points_per_item: "",
  });
  const [editingCategoryId, setEditingCategoryId] = useState(null);
  const [categoryEdit, setCategoryEdit] = useState({
    name: "",
    group_by: "",
    group_by_other: "",
  });
  const [editingTypeId, setEditingTypeId] = useState(null);
  const [typeEdit, setTypeEdit] = useState({ name: "", points_per_item: "" });
  const [openId, setOpenId] = useState(null);

  function load() {
    const query = new URLSearchParams();
    if (search.trim()) query.set("q", search.trim());
    api(`/categories/?${query}`)
      .then((d) => {
        const list = d.results || d;
        setCategories(list);
        setForm((f) => ({
          ...f,
          category: list.some((category) => String(category.id) === String(f.category))
            ? f.category
            : list[0]?.id || "",
        }));
      })
      .catch((e) => setError(e.message));
  }

  useEffect(load, [search]);

  async function addCategory(event) {
    event.preventDefault();
    setError("");
    setCategoryBusy(true);
    try {
      await api("/categories/", {
        method: "POST",
        body: {
          name: categoryName.trim(),
          group_by: groupBy,
          group_by_other: groupBy === "OTHER" ? groupByOther.trim() : "",
        },
      });
      setCategoryName("");
      setGroupBy("");
      setGroupByOther("");
      load();
    } catch (err) {
      setError(errorText(err));
    } finally {
      setCategoryBusy(false);
    }
  }

  async function add(e) {
    e.preventDefault();
    setError("");
    try {
      await api("/item-types/", {
        method: "POST",
        body: {
          category: Number(form.category),
          name: form.name,
          points_per_item: Number(form.points_per_item),
        },
      });
      setForm({ ...form, name: "" });
      load();
    } catch (err) {
      setError(errorText(err));
    }
  }

  async function toggleActive(t) {
    if (
      t.is_active &&
      !window.confirm(
        `Disable ${t.name}? It will stop earning rewards until re-enabled.`
      )
    )
      return;
    setError("");
    try {
      await api(`/item-types/${t.id}/`, {
        method: "PATCH",
        body: { is_active: !t.is_active },
      });
      load();
    } catch (err) {
      setError(err.message);
    }
  }

  function startEditCategory(c) {
    setError("");
    setEditingCategoryId(c.id);
    setCategoryEdit({
      name: c.name,
      group_by: c.group_by || "TYPE",
      group_by_other: c.group_by_other || "",
    });
  }

  async function saveCategory(id) {
    setError("");
    try {
      await api(`/categories/${id}/`, {
        method: "PATCH",
        body: {
          name: categoryEdit.name.trim(),
          group_by: categoryEdit.group_by,
          group_by_other:
            categoryEdit.group_by === "OTHER"
              ? categoryEdit.group_by_other.trim()
              : "",
        },
      });
      setEditingCategoryId(null);
      load();
    } catch (err) {
      setError(errorText(err));
    }
  }

  async function deleteCategory(c) {
    if (!window.confirm(`Delete category "${c.name}"?`)) return;
    setError("");
    try {
      await api(`/categories/${c.id}/`, { method: "DELETE" });
      load();
    } catch (err) {
      setError(errorText(err));
    }
  }

  function startEditType(t) {
    setError("");
    setEditingTypeId(t.id);
    setTypeEdit({ name: t.name, points_per_item: t.points_per_item });
  }

  async function saveType(id) {
    setError("");
    try {
      await api(`/item-types/${id}/`, {
        method: "PATCH",
        body: {
          name: typeEdit.name.trim(),
          points_per_item: Number(typeEdit.points_per_item),
        },
      });
      setEditingTypeId(null);
      load();
    } catch (err) {
      setError(errorText(err));
    }
  }

  async function deleteType(t) {
    if (!window.confirm(`Delete item type "${t.name}"?`)) return;
    setError("");
    try {
      await api(`/item-types/${t.id}/`, { method: "DELETE" });
      load();
    } catch (err) {
      setError(errorText(err));
    }
  }

  return (
    <div>
      <div className="page-head">
        <div>
          <h1>Categories & item types</h1>
          <p>
            Choose one grouping for each category. Item points are entered here;
            their UGX value comes from the active rewards policy.
          </p>
        </div>
      </div>
      {error && <div className="alert error">{error}</div>}

      <div className="card" style={{ marginBottom: "1rem" }}>
        <h3>Add category</h3>
        <form className="form row" onSubmit={addCategory}>
          <label className="field">
            Category name
            <input
              value={categoryName}
              onChange={(event) => setCategoryName(event.target.value)}
              required
              maxLength={100}
            />
          </label>
          <label className="field">
            Group values by
            <select
              value={groupBy}
              onChange={(event) => setGroupBy(event.target.value)}
              required
            >
              <option value="">Choose one</option>
              {GROUP_BY_OPTIONS.map(([value, label]) => (
                <option key={value} value={value}>{label}</option>
              ))}
            </select>
          </label>
          {groupBy === "OTHER" && (
            <label className="field">
              Describe the grouping
              <input
                value={groupByOther}
                onChange={(event) => setGroupByOther(event.target.value)}
                required
                maxLength={50}
              />
            </label>
          )}
          <button
            className="btn"
            disabled={
              categoryBusy ||
              !categoryName.trim() ||
              !groupBy ||
              (groupBy === "OTHER" && !groupByOther.trim())
            }
          >
            {categoryBusy ? "Saving…" : "Add category"}
          </button>
        </form>
      </div>

      <div className="card" style={{ marginBottom: "1rem" }}>
        <h3>Add item type</h3>
        <form className="form row" onSubmit={add}>
          <label className="field">
            Category
            <select
              value={form.category}
              onChange={(e) => setForm({ ...form, category: e.target.value })}
              required
            >
              {categories.map((c) => (
                <option key={c.id} value={c.id}>
                  {c.name}
                </option>
              ))}
            </select>
          </label>
          <label className="field">
            Name
            <input
              value={form.name}
              onChange={(e) => setForm({ ...form, name: e.target.value })}
              required
              maxLength={100}
            />
          </label>
          <label className="field">
            Points per item
            <input
              type="number"
              min="0"
              step="1"
              value={form.points_per_item}
              onChange={(e) => setForm({ ...form, points_per_item: e.target.value })}
              required
            />
          </label>
          <button className="btn" disabled={!form.category || !form.name.trim()}>
            Add
          </button>
        </form>
      </div>

      <label className="field" style={{ marginBottom: "1rem" }}>
        Search categories and item types
        <input
          type="search"
          value={search}
          onChange={(event) => setSearch(event.target.value)}
          placeholder="Search by category or item type"
        />
      </label>

      <div className="cat-grid">
        {categories.map((c, index) => (
          <div
            className={`card cat-card cat-tone-${index % 6}${openId === c.id ? " is-open" : ""}`}
            key={c.id}
          >
            {editingCategoryId === c.id ? (
              <form
                className="form row"
                onSubmit={(event) => {
                  event.preventDefault();
                  saveCategory(c.id);
                }}
                style={{ marginBottom: "0.75rem" }}
              >
                <label className="field">
                  Category name
                  <input
                    value={categoryEdit.name}
                    onChange={(event) =>
                      setCategoryEdit({ ...categoryEdit, name: event.target.value })
                    }
                    required
                    maxLength={100}
                  />
                </label>
                <label className="field">
                  Group values by
                  <select
                    value={categoryEdit.group_by}
                    onChange={(event) =>
                      setCategoryEdit({
                        ...categoryEdit,
                        group_by: event.target.value,
                      })
                    }
                    required
                  >
                    {GROUP_BY_OPTIONS.map(([value, label]) => (
                      <option key={value} value={value}>{label}</option>
                    ))}
                  </select>
                </label>
                {categoryEdit.group_by === "OTHER" && (
                  <label className="field">
                    Describe the grouping
                    <input
                      value={categoryEdit.group_by_other}
                      onChange={(event) =>
                        setCategoryEdit({
                          ...categoryEdit,
                          group_by_other: event.target.value,
                        })
                      }
                      required
                      maxLength={50}
                    />
                  </label>
                )}
                <button className="btn small">Save</button>
                <button
                  type="button"
                  className="btn ghost small"
                  onClick={() => setEditingCategoryId(null)}
                >
                  Cancel
                </button>
              </form>
            ) : (
              <div className="cat-card-head">
                <button
                  type="button"
                  className="cat-toggle"
                  aria-expanded={openId === c.id}
                  aria-controls={`cat-panel-${c.id}`}
                  onClick={() => setOpenId(openId === c.id ? null : c.id)}
                >
                  <span className="cat-toggle-text">
                    <h3>{c.name}</h3>
                    <span className="sub">
                      Values grouped by{" "}
                      {c.group_by === "OTHER"
                        ? c.group_by_other || "Other"
                        : (c.group_by || "TYPE").toLowerCase()}
                      {" · "}
                      {(c.types || []).length} item type
                      {(c.types || []).length === 1 ? "" : "s"}
                    </span>
                  </span>
                  <span className="cat-chevron" aria-hidden="true">
                    {openId === c.id ? "▴" : "▾"}
                  </span>
                </button>
                <div className="actions">
                  <button
                    className="btn ghost small"
                    onClick={() => startEditCategory(c)}
                  >
                    Edit
                  </button>
                  <button
                    className="btn ghost small"
                    onClick={() => deleteCategory(c)}
                  >
                    Delete
                  </button>
                </div>
              </div>
            )}
            {openId === c.id && (
            <div className="table-wrap cat-panel" id={`cat-panel-${c.id}`}>
              <table>
                <thead>
                  <tr>
                    <th>Type</th>
                    <th>Points / item</th>
                    <th></th>
                  </tr>
                </thead>
                <tbody>
                  {!(c.types || []).length && (
                    <tr>
                      <td colSpan={3} className="empty">
                        No item types yet.
                      </td>
                    </tr>
                  )}
                  {(c.types || []).map((t) => (
                    <tr key={t.id} style={{ opacity: t.is_active ? 1 : 0.5 }}>
                      {editingTypeId === t.id ? (
                        <>
                          <td>
                            <input
                              value={typeEdit.name}
                              onChange={(event) =>
                                setTypeEdit({
                                  ...typeEdit,
                                  name: event.target.value,
                                })
                              }
                              required
                              maxLength={100}
                              aria-label="Item type name"
                            />
                          </td>
                          <td>
                            <input
                              type="number"
                              min="0"
                              step="1"
                              value={typeEdit.points_per_item}
                              onChange={(event) =>
                                setTypeEdit({
                                  ...typeEdit,
                                  points_per_item: event.target.value,
                                })
                              }
                              required
                              aria-label="Points per item"
                            />
                          </td>
                          <td>
                            <button
                              className="btn small"
                              onClick={() => saveType(t.id)}
                            >
                              Save
                            </button>{" "}
                            <button
                              className="btn ghost small"
                              onClick={() => setEditingTypeId(null)}
                            >
                              Cancel
                            </button>
                          </td>
                        </>
                      ) : (
                        <>
                          <td>{t.name}</td>
                          <td>{Number(t.points_per_item).toLocaleString()} pts</td>
                          <td>
                            <button
                              className="btn ghost small"
                              onClick={() => toggleActive(t)}
                            >
                              {t.is_active ? "Disable" : "Enable"}
                            </button>{" "}
                            <button
                              className="btn ghost small"
                              onClick={() => startEditType(t)}
                            >
                              Edit
                            </button>{" "}
                            <button
                              className="btn ghost small"
                              onClick={() => deleteType(t)}
                            >
                              Delete
                            </button>
                          </td>
                        </>
                      )}
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            )}
          </div>
        ))}
      </div>
    </div>
  );
}
