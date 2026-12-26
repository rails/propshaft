# frozen_string_literal: true

Rails.application.routes.draw do
  get "sample/load_real_assets"
  get "sample/load_nonexistent_assets"
  get "sample/cached"
end
