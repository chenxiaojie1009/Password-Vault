"""Shared test fixtures."""
import os, sys, pytest
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

import tempfile
import runtime_paths

# Redirect before importing the engine. The fixture below drops every table.
_test_home = tempfile.TemporaryDirectory(prefix="dm-pytest-")
runtime_paths.BASE_DIR = _test_home.name

from fastapi.testclient import TestClient
from main import app
from database import engine, Base, SessionLocal


def pytest_sessionfinish(session, exitstatus):
    engine.dispose()
    _test_home.cleanup()


@pytest.fixture(autouse=True)
def clean_db():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    yield
    Base.metadata.drop_all(bind=engine)


@pytest.fixture
def client():
    with TestClient(app) as c:
        yield c


@pytest.fixture
def db():
    db = SessionLocal()
    try: yield db
    finally: db.close()


@pytest.fixture
def admin_token(client):
    from main import init_admin
    db = SessionLocal()
    init_admin(db)
    db.close()
    resp = client.post("/api/auth/login", json={"username": "admin", "password": "admin123"})
    assert resp.status_code == 200
    return {"Authorization": f"Bearer {resp.json()['access_token']}"}


@pytest.fixture
def viewer_token(client):
    from models import User
    from auth import hash_password
    db = SessionLocal()
    from main import init_admin; init_admin(db)
    viewer = User(username="viewer", password_hash=hash_password("viewer123"),
                  display_name="Viewer", role="viewer")
    db.add(viewer); db.commit(); db.close()
    resp = client.post("/api/auth/login", json={"username": "viewer", "password": "viewer123"})
    assert resp.status_code == 200
    return {"Authorization": f"Bearer {resp.json()['access_token']}"}


@pytest.fixture
def editor_token(client):
    from models import User
    from auth import hash_password
    db = SessionLocal()
    from main import init_admin; init_admin(db)
    editor = User(username="editor", password_hash=hash_password("editor123"),
                  display_name="Editor", role="editor")
    db.add(editor); db.commit(); db.close()
    resp = client.post("/api/auth/login", json={"username": "editor", "password": "editor123"})
    assert resp.status_code == 200
    return {"Authorization": f"Bearer {resp.json()['access_token']}"}


@pytest.fixture
def operator_token(client):
    from models import User
    from auth import hash_password
    db = SessionLocal()
    from main import init_admin; init_admin(db)
    operator = User(username="operator", password_hash=hash_password("operator123"),
                    display_name="Operator", role="operator")
    db.add(operator); db.commit(); db.close()
    resp = client.post("/api/auth/login", json={"username": "operator", "password": "operator123"})
    assert resp.status_code == 200
    return {"Authorization": f"Bearer {resp.json()['access_token']}"}
