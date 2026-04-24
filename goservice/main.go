package main

import (
	"database/sql"
	"net/http"

	"github.com/gorilla/mux"
)

func main() {
	var db *sql.DB
	r := mux.NewRouter()
	r.HandleFunc("/search", func(w http.ResponseWriter, r *http.Request) {
		HandleSearch(db, w, r)
	})
	r.HandleFunc("/export", HandleExport)
	r.HandleFunc("/redirect", HandleRedirect)
	r.HandleFunc("/fetch", HandleFetch)
	http.ListenAndServe(":8080", r)
}
