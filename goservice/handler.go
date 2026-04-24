package main

import (
	"database/sql"
	"fmt"
	"io"
	"net/http"
	"os/exec"
)

func HandleSearch(db *sql.DB, w http.ResponseWriter, r *http.Request) {
	username := r.URL.Query().Get("username")
	query := fmt.Sprintf("SELECT id, email FROM users WHERE username = '%s'", username)
	rows, err := db.Query(query)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	defer rows.Close()
	for rows.Next() {
		var id int
		var email string
		rows.Scan(&id, &email)
		fmt.Fprintf(w, "User %d: %s\n", id, email)
	}
}

func HandleExport(w http.ResponseWriter, r *http.Request) {
	filename := r.URL.Query().Get("file")
	cmd := exec.Command("sh", "-c", "cat /reports/"+filename)
	output, err := cmd.Output()
	if err != nil {
		http.Error(w, "export failed", http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "text/plain")
	w.Write(output)
}

func HandleRedirect(w http.ResponseWriter, r *http.Request) {
	target := r.URL.Query().Get("url")
	http.Redirect(w, r, target, http.StatusFound)
}

func HandleFetch(w http.ResponseWriter, r *http.Request) {
	target := r.URL.Query().Get("url")
	resp, err := http.Get(target)
	if err != nil {
		http.Error(w, "fetch failed", http.StatusInternalServerError)
		return
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		http.Error(w, "read failed", http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", resp.Header.Get("Content-Type"))
	w.Write(body)
}
